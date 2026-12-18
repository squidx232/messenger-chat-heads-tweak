#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

extern NSString * const kMCHPrefsSuiteName;
extern NSString * const kMCHPrefsChangedNotification;

@interface MCHPreferences : NSObject

@property (nonatomic, readonly) BOOL enabled;
@property (nonatomic, readonly) CGFloat headSize;
@property (nonatomic, readonly) NSInteger maxHeads;
@property (nonatomic, readonly) BOOL suppressBannerWhenOpen;
@property (nonatomic, readonly) BOOL hapticFeedback;
@property (nonatomic, readonly) BOOL showUnreadBadge;
@property (nonatomic, readonly) BOOL snapToEdge;
@property (nonatomic, readonly) BOOL openInLiveWindow;
@property (nonatomic, readonly) BOOL ignoreNonMessageAlerts;

+ (instancetype)sharedPreferences;
- (void)reload;

@end
