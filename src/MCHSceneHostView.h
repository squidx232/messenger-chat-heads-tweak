#import <UIKit/UIKit.h>

@interface MCHSceneHostView : UIView

@property (nonatomic, assign, readonly) BOOL isHosting;
@property (nonatomic, copy) void (^onStatusChange)(NSString *statusText, BOOL ready);
@property (nonatomic, copy) void (^onAvatarCaptured)(UIImage *avatar);

- (void)startHostingBundleID:(NSString *)bundleID openURL:(NSURL *)url needsAvatar:(BOOL)needsAvatar;
- (void)updateSceneFrame:(CGRect)bounds;
- (void)requestKeyboardFocus;
- (void)stopHostingAndRestoreFullscreen:(BOOL)openFullscreen;

@end
