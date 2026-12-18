#import "MCHSceneHostView.h"
#import <objc/runtime.h>
#import <objc/message.h>
#import "MCHPrivateHeaders.h"

static NSString * const kMCHDebugSuite = @"com.mch.bubblepop.debug";

static NSArray<NSString *> *MCHMethodNamesMatching(Class cls, NSString *substr) {
    if (!cls) return @[];
    unsigned int count = 0;
    Method *methods = class_copyMethodList(cls, &count);
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    NSString *needle = substr.lowercaseString;
    for (unsigned int i = 0; i < count; i++) {
        NSString *name = NSStringFromSelector(method_getName(methods[i]));
        if (!needle.length || [name.lowercaseString containsString:needle]) {
            [names addObject:name];
        }
    }
    if (methods) free(methods);
    return names;
}

static BOOL MCHImageHasVariance(UIImage *img) {
    if (!img) return NO;
    CGImageRef cg = img.CGImage;
    if (!cg) return NO;
    size_t w = 16, h = 16;
    uint8_t buf[16 * 16 * 4];
    memset(buf, 0, sizeof(buf));
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx = CGBitmapContextCreate(buf, w, h, 8, w * 4, cs, kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(cs);
    if (!ctx) return NO;
    CGContextDrawImage(ctx, CGRectMake(0, 0, w, h), cg);
    CGContextRelease(ctx);

    double sumR = 0, sumG = 0, sumB = 0;
    double sqR = 0, sqG = 0, sqB = 0;
    size_t n = w * h;
    for (size_t i = 0; i < n; i++) {
        double r = buf[i * 4 + 0];
        double g = buf[i * 4 + 1];
        double b = buf[i * 4 + 2];
        sumR += r; sumG += g; sumB += b;
        sqR += r * r; sqG += g * g; sqB += b * b;
    }
    double varR = (sqR / n) - (sumR / n) * (sumR / n);
    double varG = (sqG / n) - (sumG / n) * (sumG / n);
    double varB = (sqB / n) - (sumB / n) * (sumB / n);
    return (varR + varG + varB) > 250.0;
}

@interface MCHSceneHostView () <UIGestureRecognizerDelegate>
@property (nonatomic, strong) id hostedScene;
@property (nonatomic, strong) id presenter;
@property (nonatomic, strong) UIView *presentationView;
@property (nonatomic, assign) BOOL isHosting;
@property (nonatomic, assign) BOOL needsAvatarCapture;
@property (nonatomic, assign) NSInteger retryCount;
@property (nonatomic, copy) NSString *targetBundleID;
@property (nonatomic, strong) NSURL *pendingURL;
@property (nonatomic, assign) BOOL didSaveOriginalFrame;
@property (nonatomic, assign) CGRect originalSceneFrame;
@property (nonatomic, strong) id originalDeactivationReasons;
@property (nonatomic, strong) UILabel *loadingLabel;
@property (nonatomic, strong) UIActivityIndicatorView *spinner;
@property (nonatomic, strong) id focusAssertion;
@end

@implementation MCHSceneHostView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = [UIColor systemBackgroundColor];
        self.clipsToBounds = YES;

        _spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
        _spinner.hidesWhenStopped = YES;
        [self addSubview:_spinner];

        _loadingLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _loadingLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightMedium];
        _loadingLabel.textColor = [UIColor secondaryLabelColor];
        _loadingLabel.textAlignment = NSTextAlignmentCenter;
        _loadingLabel.numberOfLines = 2;
        [self addSubview:_loadingLabel];

        // Non-cancelling tap gesture to ensure keyboard focus transfers to Messenger on tap
        UITapGestureRecognizer *focusTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleFocusTap)];
        focusTap.cancelsTouchesInView = NO;
        focusTap.delaysTouchesBegan = NO;
        focusTap.delaysTouchesEnded = NO;
        focusTap.delegate = self;
        [self addGestureRecognizer:focusTap];
    }
    return self;
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)otherGestureRecognizer {
    return YES;
}

- (void)handleFocusTap {
    if (self.isHosting) {
        [self requestKeyboardFocus];
    }
}

- (void)layoutSubviews {
    [super layoutSubviews];
    self.spinner.center = CGPointMake(self.bounds.size.width / 2.0, self.bounds.size.height / 2.0 - 16.0);
    self.loadingLabel.frame = CGRectMake(24.0, self.bounds.size.height / 2.0 + 10.0, self.bounds.size.width - 48.0, 44.0);
    if (self.presentationView) {
        self.presentationView.frame = self.bounds;
        [self updateSceneFrame:self.bounds];
    }
}

- (void)showLoading:(NSString *)text {
    self.loadingLabel.hidden = NO;
    self.loadingLabel.text = text;
    [self.spinner startAnimating];
    if (self.onStatusChange) self.onStatusChange(text, NO);
}

- (void)hideLoading {
    self.loadingLabel.hidden = YES;
    [self.spinner stopAnimating];
    if (self.onStatusChange) self.onStatusChange(nil, YES);
}

- (id)findSceneForBundleID:(NSString *)bundleID {
    @try {
        Class smClass = objc_getClass("FBSceneManager");
        if (!smClass || ![smClass respondsToSelector:@selector(sharedInstance)]) return nil;
        id sm = [smClass performSelector:@selector(sharedInstance)];
        if (!sm) return nil;

        SEL passingSel = @selector(scenesPassingTest:);
        if ([sm respondsToSelector:passingSel]) {
            id (*msg)(id, SEL, BOOL (^)(id)) = (id (*)(id, SEL, BOOL (^)(id)))objc_msgSend;
            NSSet *scenes = msg(sm, passingSel, ^BOOL(id scene) {
                @try {
                    if ([scene respondsToSelector:@selector(clientProcess)]) {
                        id proc = [scene valueForKey:@"clientProcess"];
                        id bid = [proc respondsToSelector:@selector(bundleIdentifier)] ? [proc valueForKey:@"bundleIdentifier"] : nil;
                        if ([bid isKindOfClass:[NSString class]] && [bid isEqualToString:bundleID]) {
                            return YES;
                        }
                    }
                    if ([scene respondsToSelector:@selector(identifier)]) {
                        id ident = [scene valueForKey:@"identifier"];
                        if ([ident isKindOfClass:[NSString class]] && [ident containsString:bundleID]) {
                            return YES;
                        }
                    }
                } @catch (__unused NSException *e) {}
                return NO;
            });
            if (scenes.count > 0) {
                return [scenes anyObject];
            }
        }
    } @catch (NSException *ex) {
        NSLog(@"[MCH] findSceneForBundleID error: %@", ex);
    }
    return nil;
}

- (void)startHostingBundleID:(NSString *)bundleID openURL:(NSURL *)url needsAvatar:(BOOL)needsAvatar {
    self.targetBundleID = bundleID;
    self.pendingURL = url;
    self.needsAvatarCapture = needsAvatar;
    self.retryCount = 0;

    [self showLoading:@"Opening Messenger…"];
    [self attemptAttach];
}

- (void)attemptAttach {
    id scene = [self findSceneForBundleID:self.targetBundleID];
    if (!scene) {
        if (self.retryCount == 0) {
            @try {
                SpringBoard *sb = (SpringBoard *)[UIApplication sharedApplication];
                if ([sb respondsToSelector:@selector(launchApplicationWithIdentifier:suspended:)]) {
                    [sb launchApplicationWithIdentifier:self.targetBundleID suspended:YES];
                }
            } @catch (__unused NSException *e) {}
        }

        if (self.retryCount < 10) {
            self.retryCount += 1;
            __weak typeof(self) weakSelf = self;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                [weakSelf attemptAttach];
            });
            return;
        }

        [self.spinner stopAnimating];
        self.loadingLabel.text = @"Messenger isn't ready yet.\nTap Open or switch to Quick.";
        if (self.onStatusChange) self.onStatusChange(@"Messenger scene unavailable", NO);
        return;
    }

    @try {
        if (self.presenter && self.hostedScene != scene) {
            [self stopHostingAndRestoreFullscreen:NO];
        }

        self.hostedScene = scene;

        // Save original full-screen frame & deactivation reasons
        if (!self.didSaveOriginalFrame && [scene respondsToSelector:@selector(settings)]) {
            id curSettings = [scene valueForKey:@"settings"];
            if ([curSettings respondsToSelector:@selector(frame)]) {
                NSValue *frameVal = [curSettings valueForKey:@"frame"];
                if ([frameVal isKindOfClass:[NSValue class]]) {
                    self.originalSceneFrame = [frameVal CGRectValue];
                    self.didSaveOriginalFrame = YES;
                }
            }
            @try {
                if ([curSettings respondsToSelector:@selector(deactivationReasons)]) {
                    self.originalDeactivationReasons = [curSettings valueForKey:@"deactivationReasons"];
                }
            } @catch (__unused NSException *e) {}
        }
        if (!self.didSaveOriginalFrame || CGRectIsEmpty(self.originalSceneFrame)) {
            self.originalSceneFrame = [UIScreen mainScreen].bounds;
            self.didSaveOriginalFrame = YES;
        }

        // Present live scene
        if (!self.presenter && [scene respondsToSelector:@selector(uiPresentationManager)]) {
            id pm = [scene valueForKey:@"uiPresentationManager"];
            SEL createSel = @selector(createPresenterWithIdentifier:);
            if (pm && [pm respondsToSelector:createSel]) {
                id (*createMsg)(id, SEL, NSString *) = (id (*)(id, SEL, NSString *))objc_msgSend;
                self.presenter = createMsg(pm, createSel, @"BubblePopLivePresenter");
            }

            if (self.presenter) {
                SEL modSel = @selector(modifyPresentationContext:);
                if ([self.presenter respondsToSelector:modSel]) {
                    void (*modMsg)(id, SEL, void (^)(id)) = (void (*)(id, SEL, void (^)(id)))objc_msgSend;
                    modMsg(self.presenter, modSel, ^(id ctx) {
                        @try {
                            if ([ctx respondsToSelector:@selector(setAppearanceStyle:)]) {
                                [ctx setValue:@(2) forKey:@"appearanceStyle"];
                            }
                            if ([ctx respondsToSelector:@selector(setHostingPriority:)]) {
                                [ctx setValue:@(1000) forKey:@"hostingPriority"];
                            }
                        } @catch (__unused NSException *e) {}
                    });
                }

                if ([self.presenter respondsToSelector:@selector(activate)]) {
                    [self.presenter performSelector:@selector(activate)];
                }

                if ([self.presenter respondsToSelector:@selector(presentationView)]) {
                    UIView *pv = [self.presenter valueForKey:@"presentationView"];
                    if ([pv isKindOfClass:[UIView class]]) {
                        [self.presentationView removeFromSuperview];
                        self.presentationView = pv;
                        pv.frame = self.bounds;
                        pv.userInteractionEnabled = YES;
                        pv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
                        [self insertSubview:pv belowSubview:self.spinner];
                    }
                }
            }
        }

        if (!self.presentationView) {
            [self.spinner stopAnimating];
            self.loadingLabel.text = @"Live view unavailable.\nUse Quick or tap Open.";
            return;
        }

        self.isHosting = YES;
        [self updateSceneFrame:self.bounds];
        [self sendDeepLinkIfNeeded];
        [self requestKeyboardFocus];
        [self hideLoading];

        // Capture contact avatar from the live chat header if we don't have one yet
        if (self.needsAvatarCapture) {
            __weak typeof(self) weakSelf = self;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                [weakSelf tryCaptureHeaderAvatar];
            });
        }
    } @catch (NSException *ex) {
        NSLog(@"[MCH] Exception attaching FBScene: %@", ex);
        [self.spinner stopAnimating];
        self.loadingLabel.text = @"Live view error.\nTap Quick or Open.";
    }
}

- (void)updateSceneFrame:(CGRect)bounds {
    if (!self.isHosting || !self.hostedScene) return;
    if (bounds.size.width < 100 || bounds.size.height < 100) return;

    @try {
        SEL updateSel = @selector(updateSettingsWithBlock:);
        if ([self.hostedScene respondsToSelector:updateSel]) {
            void (*upd)(id, SEL, void (^)(id)) = (void (*)(id, SEL, void (^)(id)))objc_msgSend;
            CGRect targetFrame = CGRectMake(0, 0, bounds.size.width, bounds.size.height);
            upd(self.hostedScene, updateSel, ^(id settings) {
                @try {
                    if ([settings respondsToSelector:@selector(setFrame:)]) {
                        void (*setF)(id, SEL, CGRect) = (void (*)(id, SEL, CGRect))objc_msgSend;
                        setF(settings, @selector(setFrame:), targetFrame);
                    }
                    if ([settings respondsToSelector:@selector(setForeground:)]) {
                        [settings setValue:@YES forKey:@"foreground"];
                    }
                    // CRITICAL for keyboard on iOS 16: clear keyboardSuppression/deactivationReasons
                    if ([settings respondsToSelector:@selector(setDeactivationReasons:)]) {
                        void (*setDR)(id, SEL, unsigned long long) = (void (*)(id, SEL, unsigned long long))objc_msgSend;
                        setDR(settings, @selector(setDeactivationReasons:), 0ULL);
                    }
                    if ([settings respondsToSelector:@selector(setUnderLock:)]) {
                        [settings setValue:@NO forKey:@"underLock"];
                    }
                    if ([settings respondsToSelector:@selector(setInterfaceOrientation:)]) {
                        [settings setValue:@(1) forKey:@"interfaceOrientation"];
                    }
                    if ([settings respondsToSelector:@selector(setSafeAreaInsetsPortrait:)]) {
                        void (*setSA)(id, SEL, UIEdgeInsets) = (void (*)(id, SEL, UIEdgeInsets))objc_msgSend;
                        setSA(settings, @selector(setSafeAreaInsetsPortrait:), UIEdgeInsetsZero);
                    }
                    if ([settings respondsToSelector:@selector(setInterruptionPolicy:)]) {
                        void (*setIP)(id, SEL, NSInteger) = (void (*)(id, SEL, NSInteger))objc_msgSend;
                        setIP(settings, @selector(setInterruptionPolicy:), 0);
                    }
                } @catch (__unused NSException *e) {}
            });
        }
    } @catch (__unused NSException *e) {}
}

- (void)requestKeyboardFocus {
    if (!self.hostedScene) return;

    NSMutableArray *focusLog = [NSMutableArray array];
    NSArray *kfcMethods = @[];
    NSString *kfcClassName = @"nil";
    NSArray *smMethods = @[];

    @try {
        Class wsClass = objc_getClass("SBMainWorkspace");
        id ws = (wsClass && [wsClass respondsToSelector:@selector(sharedInstance)])
            ? [wsClass performSelector:@selector(sharedInstance)] : nil;
        id kfc = (ws && [ws respondsToSelector:@selector(keyboardFocusController)])
            ? [ws valueForKey:@"keyboardFocusController"] : nil;

        if (kfc) {
            kfcClassName = NSStringFromClass([kfc class]);
            kfcMethods = MCHMethodNamesMatching([kfc class], @"focus");

            // iOS 15-16: userFocusRequestForScene:reason:
            SEL reqSel = @selector(userFocusRequestForScene:reason:);
            if ([kfc respondsToSelector:reqSel]) {
                void (*msg)(id, SEL, id, NSString *) = (void (*)(id, SEL, id, NSString *))objc_msgSend;
                msg(kfc, reqSel, self.hostedScene, @"BubblePop");
                [focusLog addObject:@"kfc.userFocusRequestForScene"];
            }

            // Alternative iOS 16 selector: inputUISceneController / _focusScene:
            SEL focusSel = @selector(requestFocusForScene:reason:);
            if ([kfc respondsToSelector:focusSel]) {
                void (*msg)(id, SEL, id, NSString *) = (void (*)(id, SEL, id, NSString *))objc_msgSend;
                msg(kfc, focusSel, self.hostedScene, @"BubblePop");
                [focusLog addObject:@"kfc.requestFocusForScene"];
            }
        }

        // FrontBoard FBSceneManager focus fallback
        Class smClass = objc_getClass("FBSceneManager");
        id sm = (smClass && [smClass respondsToSelector:@selector(sharedInstance)])
            ? [smClass performSelector:@selector(sharedInstance)] : nil;
        if (sm) {
            smMethods = MCHMethodNamesMatching([sm class], @"focus");
            SEL smFocus = @selector(_setKeyboardFocusScene:);
            if ([sm respondsToSelector:smFocus]) {
                void (*msg)(id, SEL, id) = (void (*)(id, SEL, id))objc_msgSend;
                msg(sm, smFocus, self.hostedScene);
                [focusLog addObject:@"sm._setKeyboardFocusScene"];
            }
        }

        // Also update scene settings deactivationReasons=0 & foreground=YES directly
        SEL updateSel = @selector(updateSettingsWithBlock:);
        if ([self.hostedScene respondsToSelector:updateSel]) {
            void (*upd)(id, SEL, void (^)(id)) = (void (*)(id, SEL, void (^)(id)))objc_msgSend;
            upd(self.hostedScene, updateSel, ^(id settings) {
                @try {
                    if ([settings respondsToSelector:@selector(setDeactivationReasons:)]) {
                        void (*setDR)(id, SEL, unsigned long long) = (void (*)(id, SEL, unsigned long long))objc_msgSend;
                        setDR(settings, @selector(setDeactivationReasons:), 0ULL);
                    }
                    if ([settings respondsToSelector:@selector(setForeground:)]) {
                        [settings setValue:@YES forKey:@"foreground"];
                    }
                } @catch (__unused NSException *e) {}
            });
            [focusLog addObject:@"scene.deactivationReasons=0"];
        }

        // iOS 16 FBSceneKeyboardFocusTarget / BKSHIDEventDeferringToken check
        Class bkTargetCls = objc_getClass("SBKeyboardFocusTarget");
        if (bkTargetCls) {
            [focusLog addObject:[NSString stringWithFormat:@"has:%@", NSStringFromClass(bkTargetCls)]];
        }

        // Record diagnostic info once for SSH inspection if needed
        NSUserDefaults *dbg = [[NSUserDefaults alloc] initWithSuiteName:kMCHDebugSuite];
        [dbg setObject:@{
            @"kfcClass": kfcClassName,
            @"kfcMethods": kfcMethods,
            @"smFocusMethods": smMethods,
            @"focusCalls": focusLog,
            @"timestamp": [[NSDate date] description]
        } forKey:@"liveFocusDebug"];
        [dbg synchronize];
    } @catch (NSException *ex) {
        NSLog(@"[MCH] requestKeyboardFocus error: %@", ex);
    }
}

- (void)tryCaptureHeaderAvatar {
    if (!self.isHosting || !self.needsAvatarCapture || !self.presentationView) return;
    @try {
        // Render Messenger's top chat header bar (safeAreaInsets=0 so nav bar starts at y=0)
        CGRect cropRect = CGRectMake(44.0, 6.0, 36.0, 36.0);
        if (self.bounds.size.width < 120 || self.bounds.size.height < 120) return;

        UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:self.bounds.size];
        UIImage *fullSnap = [renderer imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
            [self.presentationView drawViewHierarchyInRect:self.bounds afterScreenUpdates:NO];
        }];
        if (!fullSnap.CGImage) return;

        CGFloat scale = fullSnap.scale;
        CGRect pxRect = CGRectMake(cropRect.origin.x * scale, cropRect.origin.y * scale,
                                   cropRect.size.width * scale, cropRect.size.height * scale);
        CGImageRef croppedRef = CGImageCreateWithImageInRect(fullSnap.CGImage, pxRect);
        if (!croppedRef) return;
        UIImage *cropped = [UIImage imageWithCGImage:croppedRef scale:scale orientation:UIImageOrientationUp];
        CGImageRelease(croppedRef);

        if (MCHImageHasVariance(cropped)) {
            self.needsAvatarCapture = NO;
            if (self.onAvatarCaptured) {
                self.onAvatarCaptured(cropped);
            }
        }
    } @catch (NSException *ex) {
        NSLog(@"[MCH] tryCaptureHeaderAvatar error: %@", ex);
    }
}

- (void)sendDeepLinkIfNeeded {
    if (!self.pendingURL || !self.hostedScene) return;
    NSURL *url = self.pendingURL;
    self.pendingURL = nil;

    @try {
        Class actionClass = objc_getClass("UIOpenURLAction");
        if (actionClass && [actionClass instancesRespondToSelector:@selector(initWithURL:)]) {
            id (*initMsg)(id, SEL, NSURL *) = (id (*)(id, SEL, NSURL *))objc_msgSend;
            id action = initMsg([actionClass alloc], @selector(initWithURL:), url);
            if (action && [self.hostedScene respondsToSelector:@selector(sendActions:)]) {
                void (*sendMsg)(id, SEL, NSSet *) = (void (*)(id, SEL, NSSet *))objc_msgSend;
                sendMsg(self.hostedScene, @selector(sendActions:), [NSSet setWithObject:action]);
            }
        }
    } @catch (NSException *ex) {
        NSLog(@"[MCH] sendDeepLinkIfNeeded error: %@", ex);
    }
}

- (void)stopHostingAndRestoreFullscreen:(BOOL)openFullscreen {
    if (self.presenter) {
        @try {
            if ([self.presenter respondsToSelector:@selector(deactivate)]) {
                [self.presenter performSelector:@selector(deactivate)];
            }
            if ([self.presenter respondsToSelector:@selector(invalidate)]) {
                [self.presenter performSelector:@selector(invalidate)];
            }
        } @catch (__unused NSException *e) {}
        self.presenter = nil;
    }

    [self.presentationView removeFromSuperview];
    self.presentationView = nil;

    if (self.hostedScene && self.didSaveOriginalFrame) {
        CGRect restore = self.originalSceneFrame;
        id scene = self.hostedScene;
        id origDR = self.originalDeactivationReasons;
        @try {
            SEL updateSel = @selector(updateSettingsWithBlock:);
            if ([scene respondsToSelector:updateSel]) {
                void (*upd)(id, SEL, void (^)(id)) = (void (*)(id, SEL, void (^)(id)))objc_msgSend;
                upd(scene, updateSel, ^(id settings) {
                    @try {
                        if ([settings respondsToSelector:@selector(setFrame:)]) {
                            void (*setF)(id, SEL, CGRect) = (void (*)(id, SEL, CGRect))objc_msgSend;
                            setF(settings, @selector(setFrame:), restore);
                        }
                        if (origDR && [settings respondsToSelector:@selector(setDeactivationReasons:)]) {
                            void (*setDR)(id, SEL, unsigned long long) = (void (*)(id, SEL, unsigned long long))objc_msgSend;
                            setDR(settings, @selector(setDeactivationReasons:), [origDR unsignedLongLongValue]);
                        }
                        if (!openFullscreen && [settings respondsToSelector:@selector(setForeground:)]) {
                            [settings setValue:@NO forKey:@"foreground"];
                        }
                    } @catch (__unused NSException *e) {}
                });
            }
        } @catch (__unused NSException *e) {}
    }

    self.hostedScene = nil;
    self.isHosting = NO;
    self.didSaveOriginalFrame = NO;
    self.originalDeactivationReasons = nil;
}

- (void)dealloc {
    [self stopHostingAndRestoreFullscreen:NO];
}

@end
