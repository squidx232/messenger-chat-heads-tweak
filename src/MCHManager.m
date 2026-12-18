#import "MCHManager.h"
#import "MCHWindow.h"
#import "MCHPreferences.h"

@implementation MCHMessageEntry
@end

@implementation MCHThreadItem
- (instancetype)init {
    self = [super init];
    if (self) {
        _messages = [NSMutableArray array];
    }
    return self;
}
@end

@interface MCHManager ()
@property (nonatomic, strong) NSMutableArray<MCHThreadItem *> *threads;
@property (nonatomic, strong) MCHWindow *overlayWindow;
@end

@implementation MCHManager

+ (instancetype)sharedManager {
    static MCHManager *shared = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        shared = [[MCHManager alloc] init];
    });
    return shared;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _threads = [NSMutableArray array];
    }
    return self;
}

- (void)ensureWindow {
    if (!self.overlayWindow) {
        self.overlayWindow = [[MCHWindow alloc] initWithActiveScene];
    }
    if (self.overlayWindow.hidden) {
        self.overlayWindow.hidden = NO;
    }
}

- (NSString *)threadIdentifierForRequest:(NCNotificationRequest *)request {
    if (request.threadIdentifier.length > 0) {
        return request.threadIdentifier;
    }
    NSDictionary *userInfo = request.context[@"userInfo"];
    if ([userInfo isKindOfClass:[NSDictionary class]]) {
        id tid = userInfo[@"tid"] ?: userInfo[@"thread_id"] ?: userInfo[@"uid"];
        if (tid) {
            return [NSString stringWithFormat:@"%@", tid];
        }
    }
    if (request.content.title.length > 0) {
        return request.content.title;
    }
    return request.notificationIdentifier ?: @"messenger-default";
}

- (UIImage *)extractAvatarFromRequest:(NCNotificationRequest *)request senderName:(NSString *)senderName {
    if (request.content.attachmentImage) {
        return request.content.attachmentImage;
    }

    NSArray<UNNotificationAttachment *> *attachments = request.userNotification.request.content.attachments;
    for (UNNotificationAttachment *attachment in attachments) {
        if (attachment.URL.isFileURL) {
            BOOL accessing = [attachment.URL startAccessingSecurityScopedResource];
            NSData *data = [NSData dataWithContentsOfURL:attachment.URL];
            if (accessing) {
                [attachment.URL stopAccessingSecurityScopedResource];
            }
            if (data) {
                UIImage *img = [UIImage imageWithData:data];
                if (img) {
                    return img;
                }
            }
        }
    }

    if (request.content.icon) {
        return request.content.icon;
    }

    return [self fallbackAvatarForName:senderName];
}

- (UIImage *)fallbackAvatarForName:(NSString *)name {
    CGSize size = CGSizeMake(120, 120);
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:size];
    NSString *initial = name.length > 0 ? [[name substringToIndex:1] uppercaseString] : @"M";

    return [renderer imageWithActions:^(UIGraphicsImageRendererContext * _Nonnull context) {
        CGContextRef ctx = context.CGContext;
        NSArray<UIColor *> *palette = @[
            [UIColor colorWithRed:0.00 green:0.52 blue:1.00 alpha:1.0],
            [UIColor colorWithRed:0.62 green:0.25 blue:0.95 alpha:1.0],
            [UIColor colorWithRed:0.95 green:0.28 blue:0.45 alpha:1.0],
            [UIColor colorWithRed:0.10 green:0.72 blue:0.55 alpha:1.0]
        ];
        NSUInteger idx = name.hash % palette.count;
        [palette[idx] setFill];
        CGContextFillRect(ctx, CGRectMake(0, 0, size.width, size.height));

        NSDictionary *attrs = @{
            NSFontAttributeName: [UIFont systemFontOfSize:52 weight:UIFontWeightBold],
            NSForegroundColorAttributeName: [UIColor whiteColor]
        };
        CGSize textSize = [initial sizeWithAttributes:attrs];
        [initial drawAtPoint:CGPointMake((size.width - textSize.width) / 2.0, (size.height - textSize.height) / 2.0)
              withAttributes:attrs];
    }];
}

- (void)handleNotificationRequest:(NCNotificationRequest *)request
                   fromDispatcher:(NCNotificationDispatcher *)dispatcher {
    if (![[MCHPreferences sharedPreferences] enabled]) {
        return;
    }

    NSString *threadId = [self threadIdentifierForRequest:request];
    NSString *sender = request.content.title.length > 0 ? request.content.title : @"Messenger";
    NSString *messageText = request.content.message.length > 0 ? request.content.message : @"New message";
    if (request.content.subtitle.length > 0) {
        messageText = [NSString stringWithFormat:@"%@: %@", request.content.subtitle, messageText];
    }

    dispatch_async(dispatch_get_main_queue(), ^{
        [self ensureWindow];

        MCHThreadItem *existing = nil;
        for (MCHThreadItem *item in self.threads) {
            if ([item.threadId isEqualToString:threadId]) {
                existing = item;
                break;
            }
        }

        if (!existing) {
            existing = [[MCHThreadItem alloc] init];
            existing.threadId = threadId;
            existing.senderName = sender;
            existing.avatar = [self extractAvatarFromRequest:request senderName:sender];
            [self.threads insertObject:existing atIndex:0];

            NSInteger maxHeads = [[MCHPreferences sharedPreferences] maxHeads];
            while ((NSInteger)self.threads.count > maxHeads) {
                [self.threads removeLastObject];
            }
        } else {
            existing.senderName = sender;
            UIImage *newAvatar = [self extractAvatarFromRequest:request senderName:sender];
            if (newAvatar) {
                existing.avatar = newAvatar;
            }
            [self.threads removeObject:existing];
            [self.threads insertObject:existing atIndex:0];
        }

        existing.latestRequest = request;
        existing.dispatcher = dispatcher;
        if (![self.activeThreadId isEqualToString:existing.threadId]) {
            existing.unreadCount += 1;
        }

        MCHMessageEntry *entry = [[MCHMessageEntry alloc] init];
        entry.text = messageText;
        entry.timestamp = [NSDate date];
        entry.isFromMe = NO;
        [existing.messages addObject:entry];
        if (existing.messages.count > 25) {
            [existing.messages removeObjectAtIndex:0];
        }

        [self.overlayWindow reloadHeadsAnimated:YES];
    });
}

- (void)withdrawNotificationWithRequest:(NCNotificationRequest *)request {
    // Keep chat head available until user explicitly dismisses it, or clear unread badge if opened in app.
    NSString *threadId = [self threadIdentifierForRequest:request];
    dispatch_async(dispatch_get_main_queue(), ^{
        for (MCHThreadItem *item in self.threads) {
            if ([item.threadId isEqualToString:threadId]) {
                item.unreadCount = 0;
                [self.overlayWindow reloadHeadsAnimated:NO];
                break;
            }
        }
    });
}

- (void)sendReply:(NSString *)text
        forThread:(MCHThreadItem *)thread
       completion:(void (^)(BOOL success))completion {
    NSString *trimmed = [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmed.length == 0 || !thread.latestRequest) {
        if (completion) completion(NO);
        return;
    }

    NCNotificationAction *replyAction = nil;
    for (NCNotificationAction *action in thread.latestRequest.supplementaryActions) {
        if (action.behavior == 1 ||
            [action.identifier.lowercaseString containsString:@"reply"] ||
            [action.title.lowercaseString containsString:@"reply"]) {
            replyAction = action;
            break;
        }
    }

    if (replyAction && thread.dispatcher &&
        [thread.dispatcher.delegate respondsToSelector:@selector(dispatcher:requestsExecutionOfAction:forNotificationRequest:withParameters:completion:)]) {
        NSDictionary *params = @{
            @"UIUserNotificationActionResponseTypedTextKey": trimmed,
            @"NCNotificationActionDeferClearKey": @YES
        };
        [thread.dispatcher.delegate dispatcher:thread.dispatcher
                     requestsExecutionOfAction:replyAction
                        forNotificationRequest:thread.latestRequest
                                withParameters:params
                                    completion:^(BOOL success) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (success) {
                    MCHMessageEntry *sent = [[MCHMessageEntry alloc] init];
                    sent.text = trimmed;
                    sent.timestamp = [NSDate date];
                    sent.isFromMe = YES;
                    [thread.messages addObject:sent];
                    thread.unreadCount = 0;
                    [self.overlayWindow reloadActivePanel];
                }
                if (completion) completion(success);
            });
        }];
        return;
    }

    if (completion) completion(NO);
}

- (void)openThreadInMessenger:(MCHThreadItem *)thread {
    if (!thread) return;

    thread.unreadCount = 0;
    [self.overlayWindow collapseActivePanel];

    NCNotificationAction *defaultAction = thread.latestRequest.defaultAction;
    if (defaultAction && thread.dispatcher &&
        [thread.dispatcher.delegate respondsToSelector:@selector(dispatcher:requestsExecutionOfAction:forNotificationRequest:withParameters:completion:)]) {
        [thread.dispatcher.delegate dispatcher:thread.dispatcher
                     requestsExecutionOfAction:defaultAction
                        forNotificationRequest:thread.latestRequest
                                withParameters:@{}
                                    completion:nil];
        return;
    }

    NSURL *url = defaultAction.launchURL;
    if (!url) {
        NSString *encodedId = [thread.threadId stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLPathAllowedCharacterSet]];
        url = [NSURL URLWithString:[NSString stringWithFormat:@"fb-messenger://user-thread/%@", encodedId ?: @""]];
    }

    if (url && [[UIApplication sharedApplication] canOpenURL:url]) {
        [[UIApplication sharedApplication] openURL:url options:@{} completionHandler:nil];
    } else {
        SpringBoard *sb = (SpringBoard *)[UIApplication sharedApplication];
        if ([sb respondsToSelector:@selector(launchApplicationWithIdentifier:suspended:)]) {
            [sb launchApplicationWithIdentifier:@"com.facebook.Messenger" suspended:NO];
        }
    }
}

- (void)dismissThread:(MCHThreadItem *)thread {
    if (!thread) return;
    if ([self.activeThreadId isEqualToString:thread.threadId]) {
        self.activeThreadId = nil;
    }
    [self.threads removeObject:thread];
    [self.overlayWindow reloadHeadsAnimated:YES];

    if (self.threads.count == 0 && self.overlayWindow) {
        self.overlayWindow.hidden = YES;
    }
}

- (void)dismissAllThreads {
    self.activeThreadId = nil;
    [self.threads removeAllObjects];
    [self.overlayWindow reloadHeadsAnimated:YES];
    self.overlayWindow.hidden = YES;
}

- (void)spawnTestThread {
    dispatch_async(dispatch_get_main_queue(), ^{
        [self ensureWindow];
        NSString *tid = @"mch-test-thread";
        MCHThreadItem *existing = nil;
        for (MCHThreadItem *item in self.threads) {
            if ([item.threadId isEqualToString:tid]) {
                existing = item;
                break;
            }
        }
        if (!existing) {
            existing = [[MCHThreadItem alloc] init];
            existing.threadId = tid;
            existing.senderName = @"Alex (Test)";
            existing.avatar = [self fallbackAvatarForName:existing.senderName];
            [self.threads insertObject:existing atIndex:0];
        }
        existing.unreadCount += 1;

        MCHMessageEntry *entry = [[MCHMessageEntry alloc] init];
        entry.text = @"Hey! Chat Heads are working on iOS 16.5.1!";
        entry.timestamp = [NSDate date];
        entry.isFromMe = NO;
        [existing.messages addObject:entry];

        [self.overlayWindow reloadHeadsAnimated:YES];
    });
}

@end
