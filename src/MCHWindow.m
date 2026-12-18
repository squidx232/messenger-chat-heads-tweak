#import "MCHWindow.h"
#import "MCHManager.h"
#import "MCHHeadView.h"
#import "MCHChatPanelView.h"
#import "MCHPreferences.h"

@interface MCHOverlayViewController : UIViewController
@property (nonatomic, strong) NSMutableDictionary<NSString *, MCHHeadView *> *headViews;
@property (nonatomic, strong) UIView *backdropView;
@property (nonatomic, strong) UIView *dismissTargetView;
@property (nonatomic, strong) MCHChatPanelView *chatPanel;
@property (nonatomic, assign) CGPoint collapsedAnchorPoint;
@property (nonatomic, assign) BOOL isHoveringDismiss;
@property (nonatomic, assign) CGFloat keyboardOverlap;
@property (nonatomic, strong) UIImpactFeedbackGenerator *haptic;
@end

@implementation MCHOverlayViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor clearColor];
    self.headViews = [NSMutableDictionary dictionary];
    self.haptic = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium];

    // Default anchor on right edge
    CGSize screen = self.view.bounds.size;
    self.collapsedAnchorPoint = CGPointMake(screen.width - 38.0, screen.height * 0.34);

    self.backdropView = [[UIView alloc] initWithFrame:self.view.bounds];
    self.backdropView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.backdropView.backgroundColor = [UIColor colorWithWhite:0 alpha:0.35];
    self.backdropView.alpha = 0.0;
    self.backdropView.hidden = YES;
    UITapGestureRecognizer *backdropTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(collapsePanel)];
    [self.backdropView addGestureRecognizer:backdropTap];
    [self.view addSubview:self.backdropView];

    [self setupDismissTarget];

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(keyboardWillChangeFrame:)
                                                 name:UIKeyboardWillChangeFrameNotification
                                               object:nil];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)setupDismissTarget {
    CGFloat size = 56.0;
    self.dismissTargetView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, size, size)];
    self.dismissTargetView.layer.cornerRadius = size / 2.0;
    self.dismissTargetView.backgroundColor = [UIColor colorWithWhite:0.1 alpha:0.75];
    self.dismissTargetView.layer.borderWidth = 2.0;
    self.dismissTargetView.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.85].CGColor;
    self.dismissTargetView.alpha = 0.0;
    self.dismissTargetView.transform = CGAffineTransformMakeScale(0.6, 0.6);
    self.dismissTargetView.userInteractionEnabled = NO;

    UILabel *xLabel = [[UILabel alloc] initWithFrame:self.dismissTargetView.bounds];
    xLabel.text = @"✕";
    xLabel.textColor = [UIColor whiteColor];
    xLabel.font = [UIFont systemFontOfSize:22 weight:UIFontWeightBold];
    xLabel.textAlignment = NSTextAlignmentCenter;
    [self.dismissTargetView addSubview:xLabel];

    [self.view addSubview:self.dismissTargetView];
}

- (CGPoint)dismissTargetCenter {
    CGFloat bottomInset = self.view.safeAreaInsets.bottom;
    return CGPointMake(self.view.bounds.size.width / 2.0,
                       self.view.bounds.size.height - bottomInset - 54.0);
}

- (void)reloadHeadsAnimated:(BOOL)animated {
    NSArray<MCHThreadItem *> *threads = [MCHManager sharedManager].threads;
    CGFloat headSize = [[MCHPreferences sharedPreferences] headSize];

    NSMutableSet<NSString *> *activeIds = [NSMutableSet set];
    for (MCHThreadItem *t in threads) {
        [activeIds addObject:t.threadId];
    }

    // Remove stale heads
    for (NSString *tid in [self.headViews allKeys]) {
        if (![activeIds containsObject:tid]) {
            MCHHeadView *hv = self.headViews[tid];
            [hv removeFromSuperview];
            [self.headViews removeObjectForKey:tid];
        }
    }

    // Add or update heads
    for (MCHThreadItem *t in threads) {
        MCHHeadView *hv = self.headViews[t.threadId];
        if (!hv) {
            hv = [[MCHHeadView alloc] initWithThread:t size:headSize];
            hv.center = self.collapsedAnchorPoint;
            [self wireHeadCallbacks:hv];
            [self.view addSubview:hv];
            self.headViews[t.threadId] = hv;
            [hv pulse];
        } else {
            [hv updateWithThread:t];
        }
        hv.selectedState = ([MCHManager sharedManager].activeThreadId != nil &&
                            [[MCHManager sharedManager].activeThreadId isEqualToString:t.threadId]);
    }

    [self layoutHeadsAnimated:animated];
    [self reloadActivePanel];
}

- (void)wireHeadCallbacks:(MCHHeadView *)headView {
    __weak typeof(self) weakSelf = self;

    headView.onTap = ^(MCHHeadView *hv) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;

        NSString *currentActive = [MCHManager sharedManager].activeThreadId;
        if ([currentActive isEqualToString:hv.thread.threadId]) {
            [strongSelf collapsePanel];
        } else {
            [strongSelf expandThread:hv.thread];
        }
    };

    headView.onDragBegan = ^(MCHHeadView *hv, CGPoint center) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        if ([MCHManager sharedManager].activeThreadId != nil) {
            [strongSelf collapsePanel];
        }
        [strongSelf.view bringSubviewToFront:hv];
        [strongSelf showDismissTarget:YES];
        if ([[MCHPreferences sharedPreferences] hapticFeedback]) {
            [strongSelf.haptic prepare];
        }
    };

    headView.onDragChanged = ^(MCHHeadView *hv, CGPoint center) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;

        CGPoint targetCenter = [strongSelf dismissTargetCenter];
        CGFloat dist = hypot(center.x - targetCenter.x, center.y - targetCenter.y);
        BOOL hovering = (dist < 62.0);
        if (hovering != strongSelf.isHoveringDismiss) {
            strongSelf.isHoveringDismiss = hovering;
            if (hovering && [[MCHPreferences sharedPreferences] hapticFeedback]) {
                [strongSelf.haptic impactOccurred];
            }
            [UIView animateWithDuration:0.18 animations:^{
                strongSelf.dismissTargetView.transform = hovering ? CGAffineTransformMakeScale(1.22, 1.22) : CGAffineTransformIdentity;
                strongSelf.dismissTargetView.backgroundColor = hovering
                    ? [UIColor systemRedColor]
                    : [UIColor colorWithWhite:0.1 alpha:0.75];
            }];
        }
    };

    headView.onDragEnded = ^(MCHHeadView *hv, CGPoint center, CGPoint velocity) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;

        BOOL shouldDismiss = strongSelf.isHoveringDismiss;
        strongSelf.isHoveringDismiss = NO;
        [strongSelf showDismissTarget:NO];

        if (shouldDismiss) {
            [UIView animateWithDuration:0.2 animations:^{
                hv.alpha = 0.0;
                hv.transform = CGAffineTransformMakeScale(0.3, 0.3);
            } completion:^(BOOL finished) {
                [[MCHManager sharedManager] dismissThread:hv.thread];
            }];
            return;
        }

        CGPoint clamped = [strongSelf snappedPointForPoint:center velocity:velocity headSize:hv.bounds.size.width];
        strongSelf.collapsedAnchorPoint = clamped;
        [strongSelf layoutHeadsAnimated:YES];
    };
}

- (void)showDismissTarget:(BOOL)show {
    self.dismissTargetView.center = [self dismissTargetCenter];
    [self.view bringSubviewToFront:self.dismissTargetView];
    [UIView animateWithDuration:0.22 delay:0 usingSpringWithDamping:0.75 initialSpringVelocity:0.6 options:0 animations:^{
        self.dismissTargetView.alpha = show ? 1.0 : 0.0;
        self.dismissTargetView.transform = show ? CGAffineTransformIdentity : CGAffineTransformMakeScale(0.6, 0.6);
        self.dismissTargetView.backgroundColor = [UIColor colorWithWhite:0.1 alpha:0.75];
    } completion:nil];
}

- (CGPoint)snappedPointForPoint:(CGPoint)point velocity:(CGPoint)velocity headSize:(CGFloat)headSize {
    UIEdgeInsets safe = self.view.safeAreaInsets;
    CGSize bounds = self.view.bounds.size;
    CGFloat margin = 10.0;
    CGFloat half = headSize / 2.0;

    CGFloat minY = safe.top + half + margin;
    CGFloat maxY = bounds.height - safe.bottom - half - margin;
    CGFloat y = MIN(MAX(point.y + velocity.y * 0.08, minY), maxY);

    BOOL snapToEdge = [[MCHPreferences sharedPreferences] snapToEdge];
    CGFloat x;
    if (snapToEdge) {
        CGFloat projectedX = point.x + velocity.x * 0.1;
        x = (projectedX < bounds.width / 2.0) ? (safe.left + half + margin) : (bounds.width - safe.right - half - margin);
    } else {
        x = MIN(MAX(point.x, safe.left + half + margin), bounds.width - safe.right - half - margin);
    }
    return CGPointMake(x, y);
}

- (void)layoutHeadsAnimated:(BOOL)animated {
    NSArray<MCHThreadItem *> *threads = [MCHManager sharedManager].threads;
    BOOL expanded = ([MCHManager sharedManager].activeThreadId != nil);
    CGFloat headSize = [[MCHPreferences sharedPreferences] headSize];

    void (^layoutBlock)(void) = ^{
        if (expanded) {
            UIEdgeInsets safe = self.view.safeAreaInsets;
            CGFloat spacing = 12.0;
            CGFloat rightEdge = self.view.bounds.size.width - safe.right - 16.0 - headSize / 2.0;
            CGFloat rowY = safe.top + 10.0 + headSize / 2.0;

            for (NSInteger i = 0; i < (NSInteger)threads.count; i++) {
                MCHThreadItem *t = threads[i];
                MCHHeadView *hv = self.headViews[t.threadId];
                hv.center = CGPointMake(rightEdge - i * (headSize + spacing), rowY);
                hv.alpha = 1.0;
                [self.view bringSubviewToFront:hv];
            }
        } else {
            // Stack collapsed heads cleanly at the anchor point
            for (NSInteger i = (NSInteger)threads.count - 1; i >= 0; i--) {
                MCHThreadItem *t = threads[i];
                MCHHeadView *hv = self.headViews[t.threadId];
                CGFloat offset = MIN(i, 2) * 4.0;
                BOOL isLeft = self.collapsedAnchorPoint.x < self.view.bounds.size.width / 2.0;
                hv.center = CGPointMake(self.collapsedAnchorPoint.x + (isLeft ? offset : -offset),
                                        self.collapsedAnchorPoint.y + offset);
                hv.alpha = (i < 3) ? 1.0 : 0.0;
                [self.view bringSubviewToFront:hv];
            }
        }
    };

    if (animated) {
        [UIView animateWithDuration:0.32 delay:0 usingSpringWithDamping:0.74 initialSpringVelocity:0.6 options:0 animations:layoutBlock completion:nil];
    } else {
        layoutBlock();
    }
}

- (void)expandThread:(MCHThreadItem *)thread {
    if (!thread) return;
    [MCHManager sharedManager].activeThreadId = thread.threadId;
    thread.unreadCount = 0;

    for (MCHThreadItem *t in [MCHManager sharedManager].threads) {
        self.headViews[t.threadId].selectedState = [t.threadId isEqualToString:thread.threadId];
        [self.headViews[t.threadId] updateWithThread:t];
    }

    self.backdropView.hidden = NO;
    [self.view bringSubviewToFront:self.backdropView];

    [self ensureChatPanel];
    BOOL useLive = [[MCHPreferences sharedPreferences] openInLiveWindow] &&
                   ![thread.threadId isEqualToString:@"mch-test-thread"];
    NSURL *deepLink = [[MCHManager sharedManager] deepLinkURLForThread:thread];
    [self.chatPanel configureWithThread:thread liveMode:useLive deepLinkURL:deepLink];
    [self layoutChatPanel];

    self.chatPanel.alpha = 0.0;
    self.chatPanel.transform = CGAffineTransformMakeScale(0.94, 0.94);
    [self.view bringSubviewToFront:self.chatPanel];

    [self layoutHeadsAnimated:YES];

    [UIView animateWithDuration:0.25 delay:0 usingSpringWithDamping:0.82 initialSpringVelocity:0.5 options:0 animations:^{
        self.backdropView.alpha = 1.0;
        self.chatPanel.alpha = 1.0;
        self.chatPanel.transform = CGAffineTransformIdentity;
    } completion:nil];
}

- (void)collapsePanel {
    if ([MCHManager sharedManager].activeThreadId == nil) return;
    [MCHManager sharedManager].activeThreadId = nil;
    [self.view endEditing:YES];
    [self.chatPanel teardownLiveHost:NO];

    for (MCHHeadView *hv in self.headViews.allValues) {
        hv.selectedState = NO;
    }

    [self layoutHeadsAnimated:YES];

    [UIView animateWithDuration:0.2 animations:^{
        self.backdropView.alpha = 0.0;
        self.chatPanel.alpha = 0.0;
        self.chatPanel.transform = CGAffineTransformMakeScale(0.94, 0.94);
    } completion:^(BOOL finished) {
        if ([MCHManager sharedManager].activeThreadId == nil) {
            self.backdropView.hidden = YES;
            self.chatPanel.hidden = YES;
        }
    }];
}

- (void)ensureChatPanel {
    if (!self.chatPanel) {
        self.chatPanel = [[MCHChatPanelView alloc] initWithFrame:CGRectMake(14, 140, self.view.bounds.size.width - 28, 380)];
        __weak typeof(self) weakSelf = self;
        self.chatPanel.onClose = ^{
            [weakSelf collapsePanel];
        };
        self.chatPanel.onOpenInMessenger = ^(MCHThreadItem *thread) {
            [[MCHManager sharedManager] openThreadInMessenger:thread];
        };
        self.chatPanel.onSendReply = ^(MCHThreadItem *thread, NSString *text) {
            [[MCHManager sharedManager] sendReply:text forThread:thread completion:^(BOOL success, NSString *errorMessage) {
                if (!success && errorMessage.length > 0) {
                    [weakSelf.chatPanel showStatusBanner:errorMessage];
                }
            }];
        };
        self.chatPanel.onModeChanged = ^(BOOL liveMode) {
            [weakSelf layoutChatPanel];
        };
        self.chatPanel.onAvatarCaptured = ^(MCHThreadItem *thread, UIImage *avatar) {
            [[MCHManager sharedManager] updateAvatar:avatar forThread:thread];
        };
        [self.view addSubview:self.chatPanel];
    }
    self.chatPanel.hidden = NO;
}

- (void)layoutChatPanel {
    if (!self.chatPanel || self.chatPanel.hidden) return;
    UIEdgeInsets safe = self.view.safeAreaInsets;
    CGFloat headSize = [[MCHPreferences sharedPreferences] headSize];
    CGFloat topY = safe.top + 10.0 + headSize + 12.0;
    CGFloat bottomLimit = self.view.bounds.size.height - MAX(safe.bottom + 16.0, self.keyboardOverlap + 10.0);
    CGFloat maxHeight = MAX(220.0, bottomLimit - topY);
    CGFloat desiredHeight = self.chatPanel.liveMode ? 540.0 : 420.0;
    CGFloat panelHeight = MIN(desiredHeight, maxHeight);
    self.chatPanel.frame = CGRectMake(14.0, topY, self.view.bounds.size.width - 28.0, panelHeight);
}

- (void)reloadActivePanel {
    NSString *activeId = [MCHManager sharedManager].activeThreadId;
    if (!activeId || !self.chatPanel || self.chatPanel.hidden) return;
    for (MCHThreadItem *t in [MCHManager sharedManager].threads) {
        if ([t.threadId isEqualToString:activeId]) {
            if (!self.chatPanel.liveMode) {
                [self.chatPanel reloadMessages];
            }
            break;
        }
    }
}

- (void)keyboardWillChangeFrame:(NSNotification *)note {
    CGRect endFrame = [note.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue];
    CGRect converted = [self.view convertRect:endFrame fromView:nil];
    CGFloat overlap = MAX(0.0, self.view.bounds.size.height - converted.origin.y);
    self.keyboardOverlap = overlap;

    NSTimeInterval duration = [note.userInfo[UIKeyboardAnimationDurationUserInfoKey] doubleValue];
    [UIView animateWithDuration:duration > 0 ? duration : 0.25 animations:^{
        [self layoutChatPanel];
    }];
}

@end

@interface MCHWindow ()
@property (nonatomic, strong) MCHOverlayViewController *overlayVC;
@end

@implementation MCHWindow

- (instancetype)initWithActiveScene {
    UIWindowScene *activeScene = nil;

    // In SpringBoard on iOS 16, picking the windowScene from an existing visible main-screen window
    // avoids attaching to non-display scenes (e.g. SystemAperture or background scenes).
    for (UIWindow *win in [UIApplication sharedApplication].windows) {
        if (win.windowScene && win.screen == [UIScreen mainScreen] && !win.hidden && win.bounds.size.width > 100) {
            NSString *cls = NSStringFromClass([win class]);
            if ([cls containsString:@"HomeScreen"] || [cls containsString:@"Main"] || [cls containsString:@"Wallpaper"]) {
                activeScene = win.windowScene;
                break;
            }
            if (!activeScene) {
                activeScene = win.windowScene;
            }
        }
    }

    if (!activeScene) {
        for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
            if ([scene isKindOfClass:[UIWindowScene class]]) {
                UIWindowScene *ws = (UIWindowScene *)scene;
                if (ws.screen == [UIScreen mainScreen] && ws.activationState == UISceneActivationStateForegroundActive) {
                    activeScene = ws;
                    break;
                }
                if (!activeScene && ws.screen == [UIScreen mainScreen]) {
                    activeScene = ws;
                }
            }
        }
    }

    NSLog(@"[MCH] initWithActiveScene selected scene: %@ (connectedScenes=%lu)", activeScene, (unsigned long)[UIApplication sharedApplication].connectedScenes.count);

    if (activeScene) {
        self = [super initWithWindowScene:activeScene];
        self.frame = activeScene.coordinateSpace.bounds;
    } else {
        self = [super initWithFrame:[UIScreen mainScreen].bounds];
    }

    if (self) {
        self.windowLevel = UIWindowLevelAlert + 50.0;
        self.backgroundColor = [UIColor clearColor];
        self.clipsToBounds = NO;

        _overlayVC = [[MCHOverlayViewController alloc] init];
        self.rootViewController = _overlayVC;
    }
    return self;
}

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *hitView = [super hitTest:point withEvent:event];
    if (hitView == self || hitView == self.rootViewController.view) {
        return nil;
    }
    return hitView;
}

- (void)reloadHeadsAnimated:(BOOL)animated {
    [self.overlayVC reloadHeadsAnimated:animated];
}

- (void)reloadActivePanel {
    [self.overlayVC reloadActivePanel];
}

- (void)collapseActivePanel {
    [self.overlayVC collapsePanel];
}

@end
