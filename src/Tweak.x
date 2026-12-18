#import "MCHPrivateHeaders.h"
#import "MCHManager.h"
#import "MCHPreferences.h"

static NSString * const kMessengerBundleID = @"com.facebook.Messenger";

static void MCHReloadPreferencesCallback(CFNotificationCenterRef center,
                                         void *observer,
                                         CFStringRef name,
                                         const void *object,
                                         CFDictionaryRef userInfo) {
    [[MCHPreferences sharedPreferences] reload];
    if (![[MCHPreferences sharedPreferences] enabled]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [[MCHManager sharedManager] dismissAllThreads];
        });
    }
}

static void MCHTestHeadCallback(CFNotificationCenterRef center,
                                void *observer,
                                CFStringRef name,
                                const void *object,
                                CFDictionaryRef userInfo) {
    NSLog(@"[MCH] Received TestHead Darwin notification!");
    [[MCHManager sharedManager] spawnTestThread];
}

%hook NCNotificationDispatcher

- (void)postNotificationWithRequest:(NCNotificationRequest *)request {
    NSLog(@"[MCH] postNotificationWithRequest section=%@", request.sectionIdentifier);
    if ([request.sectionIdentifier isEqualToString:kMessengerBundleID]) {
        [[MCHManager sharedManager] handleNotificationRequest:request fromDispatcher:self];

        MCHPreferences *prefs = [MCHPreferences sharedPreferences];
        if (prefs.enabled && prefs.suppressBannerWhenOpen &&
            [MCHManager sharedManager].activeThreadId != nil) {
            return;
        }
    }
    %orig;
}

- (void)modifyNotificationWithRequest:(NCNotificationRequest *)request {
    if ([request.sectionIdentifier isEqualToString:kMessengerBundleID]) {
        [[MCHManager sharedManager] handleNotificationRequest:request fromDispatcher:self];
    }
    %orig;
}

- (void)withdrawNotificationWithRequest:(NCNotificationRequest *)request {
    if ([request.sectionIdentifier isEqualToString:kMessengerBundleID]) {
        [[MCHManager sharedManager] withdrawNotificationWithRequest:request];
    }
    %orig;
}

%end

%ctor {
    NSLog(@"[MCH] MessengerChatHeads loaded in process: %@", [NSProcessInfo processInfo].processName);
    CFNotificationCenterAddObserver(
        CFNotificationCenterGetDarwinNotifyCenter(),
        NULL,
        MCHReloadPreferencesCallback,
        (__bridge CFStringRef)kMCHPrefsChangedNotification,
        NULL,
        CFNotificationSuspensionBehaviorDeliverImmediately
    );
    CFNotificationCenterAddObserver(
        CFNotificationCenterGetDarwinNotifyCenter(),
        NULL,
        MCHTestHeadCallback,
        CFSTR("com.mch.messengerchatheads/TestHead"),
        NULL,
        CFNotificationSuspensionBehaviorDeliverImmediately
    );
}
