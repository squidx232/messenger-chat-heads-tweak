#import "MCHPreferences.h"

NSString * const kMCHPrefsSuiteName = @"com.mch.messengerchatheads";
NSString * const kMCHPrefsChangedNotification = @"com.mch.messengerchatheads/ReloadPrefs";

@interface MCHPreferences ()
@property (nonatomic, strong) NSUserDefaults *defaults;
@end

@implementation MCHPreferences

+ (instancetype)sharedPreferences {
    static MCHPreferences *shared = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        shared = [[MCHPreferences alloc] init];
    });
    return shared;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        // Using NSUserDefaults suite works cleanly under Dopamine roothide without hardcoded /var/mobile paths.
        _defaults = [[NSUserDefaults alloc] initWithSuiteName:kMCHPrefsSuiteName];
        [_defaults registerDefaults:@{
            @"enabled": @YES,
            @"headSize": @(58.0),
            @"maxHeads": @(5),
            @"suppressBannerWhenOpen": @NO,
            @"hapticFeedback": @YES,
            @"showUnreadBadge": @YES,
            @"snapToEdge": @YES,
            @"openInLiveWindow": @YES,
            @"ignoreNonMessageAlerts": @YES
        }];
        [self reload];
    }
    return self;
}

- (void)reload {
    [self.defaults synchronize];
}

- (BOOL)enabled {
    return [self.defaults boolForKey:@"enabled"];
}

- (CGFloat)headSize {
    CGFloat size = [self.defaults doubleForKey:@"headSize"];
    return (size >= 40.0 && size <= 84.0) ? size : 58.0;
}

- (NSInteger)maxHeads {
    NSInteger max = [self.defaults integerForKey:@"maxHeads"];
    return (max >= 1 && max <= 10) ? max : 5;
}

- (BOOL)suppressBannerWhenOpen {
    return [self.defaults boolForKey:@"suppressBannerWhenOpen"];
}

- (BOOL)hapticFeedback {
    return [self.defaults boolForKey:@"hapticFeedback"];
}

- (BOOL)showUnreadBadge {
    return [self.defaults boolForKey:@"showUnreadBadge"];
}

- (BOOL)snapToEdge {
    return [self.defaults boolForKey:@"snapToEdge"];
}

- (BOOL)openInLiveWindow {
    return [self.defaults boolForKey:@"openInLiveWindow"];
}

- (BOOL)ignoreNonMessageAlerts {
    return [self.defaults boolForKey:@"ignoreNonMessageAlerts"];
}

@end
