#import <UIKit/UIKit.h>

@interface MCHSceneHostView : UIView

@property (nonatomic, assign, readonly) BOOL isHosting;
@property (nonatomic, copy) void (^onStatusChange)(NSString *statusText, BOOL ready);

- (void)startHostingBundleID:(NSString *)bundleID openURL:(NSURL *)url;
- (void)updateSceneFrame:(CGRect)bounds;
- (void)stopHostingAndRestoreFullscreen:(BOOL)openFullscreen;

@end
