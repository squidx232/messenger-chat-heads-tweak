#import "MCHSceneHostView.h"
#import <objc/runtime.h>
#import <objc/message.h>
#import "MCHPrivateHeaders.h"

@interface MCHSceneHostView ()
@property (nonatomic, strong) id hostedScene;
@property (nonatomic, strong) id presenter;
@property (nonatomic, strong) UIView *presentationView;
@property (nonatomic, assign) BOOL isHosting;
@property (nonatomic, assign) NSInteger retryCount;
@property (nonatomic, copy) NSString *targetBundleID;
@property (nonatomic, strong) NSURL *pendingURL;
@property (nonatomic, assign) BOOL didSaveOriginalFrame;
@property (nonatomic, assign) CGRect originalSceneFrame;
@property (nonatomic, strong) UILabel *loadingLabel;
@property (nonatomic, strong) UIActivityIndicatorView *spinner;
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
    }
    return self;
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

- (void)startHostingBundleID:(NSString *)bundleID openURL:(NSURL *)url {
    self.targetBundleID = bundleID;
    self.pendingURL = url;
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
        // Detach previous presenter if switching threads
        if (self.presenter && self.hostedScene != scene) {
            [self stopHostingAndRestoreFullscreen:NO];
        }

        self.hostedScene = scene;

        // Save original full-screen frame so closing restores Messenger cleanly
        if (!self.didSaveOriginalFrame && [scene respondsToSelector:@selector(settings)]) {
            id curSettings = [scene valueForKey:@"settings"];
            if ([curSettings respondsToSelector:@selector(frame)]) {
                NSValue *frameVal = [curSettings valueForKey:@"frame"];
                if ([frameVal isKindOfClass:[NSValue class]]) {
                    self.originalSceneFrame = [frameVal CGRectValue];
                    self.didSaveOriginalFrame = YES;
                }
            }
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
        [self hideLoading];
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
                    if ([settings respondsToSelector:@selector(setInterfaceOrientation:)]) {
                        [settings setValue:@(1) forKey:@"interfaceOrientation"];
                    }
                } @catch (__unused NSException *e) {}
            });
        }
    } @catch (__unused NSException *e) {}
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
}

- (void)dealloc {
    [self stopHostingAndRestoreFullscreen:NO];
}

@end
