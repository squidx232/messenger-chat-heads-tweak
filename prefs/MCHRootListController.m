#import "MCHRootListController.h"
#import <Preferences/PSSpecifier.h>

@implementation MCHRootListController

- (NSArray *)specifiers {
    if (!_specifiers) {
        _specifiers = [self loadSpecifiersFromPlistName:@"Root" target:self];
    }
    return _specifiers;
}

- (void)sendTestChatHead {
    CFNotificationCenterPostNotification(
        CFNotificationCenterGetDarwinNotifyCenter(),
        CFSTR("com.mch.messengerchatheads/TestHead"),
        NULL,
        NULL,
        true
    );
}

@end
