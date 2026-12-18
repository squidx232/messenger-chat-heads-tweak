#import <UIKit/UIKit.h>

@interface MCHWindow : UIWindow

- (instancetype)initWithActiveScene;
- (void)reloadHeadsAnimated:(BOOL)animated;
- (void)reloadActivePanel;
- (void)collapseActivePanel;

@end
