#import "MCHManager.h"
#import "MCHWindow.h"
#import "MCHPreferences.h"
#import <objc/runtime.h>
#import <Contacts/Contacts.h>

static NSString * const kMCHHistorySuiteName = @"com.mch.messengerchatheads.history";
static NSString * const kMCHDebugSuiteName   = @"com.mch.bubblepop.debug";
static NSString * const kMCHHistoryKey       = @"threads";

static id MCHSafeValueForKey(id obj, NSString *key) {
    if (!obj || key.length == 0) return nil;
    @try {
        SEL sel = NSSelectorFromString(key);
        if ([obj respondsToSelector:sel]) {
            return [obj valueForKey:key];
        }
    } @catch (__unused NSException *e) {
    }
    return nil;
}

static BOOL MCHIsAppLogoLikeImage(UIImage *candidate, UIImage *appIcon) {
    if (!candidate) return YES;
    if (appIcon && candidate == appIcon) return YES;
    if (appIcon && CGSizeEqualToSize(candidate.size, appIcon.size)) {
        NSData *a = UIImagePNGRepresentation(candidate);
        NSData *b = UIImagePNGRepresentation(appIcon);
        if (a && b && [a isEqualToData:b]) return YES;
    }
    return NO;
}

static UIImage *MCHImageFromObject(id obj, NSInteger depth) {
    if (!obj || depth > 3) return nil;
    if ([obj isKindOfClass:[UIImage class]]) {
        UIImage *img = (UIImage *)obj;
        return (img.size.width > 1 && img.size.height > 1) ? img : nil;
    }
    if ([obj isKindOfClass:[NSData class]]) {
        UIImage *img = [UIImage imageWithData:(NSData *)obj];
        return (img.size.width > 1 && img.size.height > 1) ? img : nil;
    }
    if ([obj isKindOfClass:[NSURL class]]) {
        NSURL *url = (NSURL *)obj;
        if (url.isFileURL) {
            BOOL accessing = [url startAccessingSecurityScopedResource];
            NSData *data = [NSData dataWithContentsOfURL:url];
            if (accessing) [url stopAccessingSecurityScopedResource];
            if (data) {
                UIImage *img = [UIImage imageWithData:data];
                return (img.size.width > 1 && img.size.height > 1) ? img : nil;
            }
        }
        return nil;
    }
    if ([obj isKindOfClass:[NSString class]]) {
        NSString *s = (NSString *)obj;
        if ([s hasPrefix:@"/"]) {
            UIImage *img = [UIImage imageWithContentsOfFile:s];
            return (img.size.width > 1 && img.size.height > 1) ? img : nil;
        }
        return nil;
    }

    // Try common INImage / _UNNotificationIcon / _UNNotificationContact keys
    NSArray<NSString *> *keys = @[
        @"image", @"_imageData", @"imageData", @"_uri", @"uri",
        @"contentURL", @"url", @"URL", @"path", @"fileURL",
        @"imageValue", @"displayImage", @"avatarImage", @"senderImage"
    ];
    for (NSString *k in keys) {
        id val = MCHSafeValueForKey(obj, k);
        if (val && val != obj) {
            UIImage *img = MCHImageFromObject(val, depth + 1);
            if (img) return img;
        }
    }
    return nil;
}

static NSArray<NCNotificationAction *> *MCHFlattenActions(id supp) {
    NSMutableArray<NCNotificationAction *> *result = [NSMutableArray array];
    if (!supp) return result;

    if ([supp isKindOfClass:[NSDictionary class]]) {
        for (id val in [(NSDictionary *)supp allValues]) {
            if ([val isKindOfClass:[NSArray class]]) {
                for (id item in (NSArray *)val) {
                    if ([item respondsToSelector:@selector(identifier)]) {
                        [result addObject:item];
                    }
                }
            } else if ([val respondsToSelector:@selector(identifier)]) {
                [result addObject:val];
            }
        }
    } else if ([supp isKindOfClass:[NSArray class]]) {
        for (id item in (NSArray *)supp) {
            if ([item respondsToSelector:@selector(identifier)]) {
                [result addObject:item];
            }
        }
    }
    return result;
}

static NSArray<NSString *> *MCHPropertyNames(id obj) {
    if (!obj) return @[];
    unsigned int count = 0;
    objc_property_t *props = class_copyPropertyList([obj class], &count);
    NSMutableArray<NSString *> *names = [NSMutableArray arrayWithCapacity:count];
    for (unsigned int i = 0; i < count; i++) {
        [names addObject:@(property_getName(props[i]))];
    }
    if (props) free(props);
    return names;
}

static NSURL *MCHFindAvatarURLInDict(id obj, NSInteger depth) {
    if (!obj || depth > 3) return nil;
    if ([obj isKindOfClass:[NSDictionary class]]) {
        NSDictionary *dict = (NSDictionary *)obj;
        for (NSString *k in dict) {
            if (![k isKindOfClass:[NSString class]]) continue;
            NSString *lk = k.lowercaseString;
            id val = dict[k];
            if ([val isKindOfClass:[NSString class]]) {
                NSString *sv = (NSString *)val;
                if ([sv hasPrefix:@"https://"] &&
                    ([lk containsString:@"avatar"] || [lk containsString:@"profile"] ||
                     [lk containsString:@"pic"] || [lk containsString:@"photo"] ||
                     [lk containsString:@"image"] || [lk containsString:@"img"] ||
                     [lk containsString:@"thumb"])) {
                    NSURL *url = [NSURL URLWithString:sv];
                    if (url) return url;
                }
            } else if ([val isKindOfClass:[NSDictionary class]] || [val isKindOfClass:[NSArray class]]) {
                NSURL *found = MCHFindAvatarURLInDict(val, depth + 1);
                if (found) return found;
            }
        }
    } else if ([obj isKindOfClass:[NSArray class]]) {
        for (id item in (NSArray *)obj) {
            NSURL *found = MCHFindAvatarURLInDict(item, depth + 1);
            if (found) return found;
        }
    }
    return nil;
}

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
@property (nonatomic, strong) NSUserDefaults *historyDefaults;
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
        _historyDefaults = [[NSUserDefaults alloc] initWithSuiteName:kMCHHistorySuiteName];
        [self loadHistory];
    }
    return self;
}

#pragma mark - Persistence

- (void)loadHistory {
    NSArray *saved = [self.historyDefaults arrayForKey:kMCHHistoryKey];
    if (![saved isKindOfClass:[NSArray class]]) return;

    for (NSDictionary *dict in saved) {
        if (![dict isKindOfClass:[NSDictionary class]]) continue;
        NSString *tid = dict[@"threadId"];
        if (![tid isKindOfClass:[NSString class]] || tid.length == 0) continue;

        MCHThreadItem *item = [[MCHThreadItem alloc] init];
        item.threadId = tid;
        item.senderName = [dict[@"senderName"] isKindOfClass:[NSString class]] ? dict[@"senderName"] : @"Messenger";
        item.unreadCount = [dict[@"unreadCount"] integerValue];

        NSData *avatarData = dict[@"avatarData"];
        if ([avatarData isKindOfClass:[NSData class]]) {
            UIImage *img = [UIImage imageWithData:avatarData];
            if (img) {
                item.avatar = img;
                item.hasRealAvatar = [dict[@"hasRealAvatar"] boolValue];
            }
        }
        if (!item.avatar) {
            item.avatar = [self fallbackAvatarForName:item.senderName];
            item.hasRealAvatar = NO;
        }

        NSArray *msgs = dict[@"messages"];
        if ([msgs isKindOfClass:[NSArray class]]) {
            for (NSDictionary *m in msgs) {
                if (![m isKindOfClass:[NSDictionary class]]) continue;
                NSString *text = m[@"text"];
                if (![text isKindOfClass:[NSString class]]) continue;
                MCHMessageEntry *entry = [[MCHMessageEntry alloc] init];
                entry.text = text;
                entry.isFromMe = [m[@"isFromMe"] boolValue];
                NSTimeInterval ts = [m[@"timestamp"] doubleValue];
                entry.timestamp = ts > 0 ? [NSDate dateWithTimeIntervalSince1970:ts] : [NSDate date];
                [item.messages addObject:entry];
            }
        }

        [self.threads addObject:item];
    }
}

- (void)saveHistory {
    NSMutableArray *serialized = [NSMutableArray array];
    NSInteger limit = MIN((NSInteger)self.threads.count, 10);
    for (NSInteger i = 0; i < limit; i++) {
        MCHThreadItem *item = self.threads[i];
        NSMutableArray *msgs = [NSMutableArray array];
        NSInteger start = MAX(0, (NSInteger)item.messages.count - 50);
        for (NSInteger j = start; j < (NSInteger)item.messages.count; j++) {
            MCHMessageEntry *e = item.messages[j];
            [msgs addObject:@{
                @"text": e.text ?: @"",
                @"isFromMe": @(e.isFromMe),
                @"timestamp": @([e.timestamp timeIntervalSince1970])
            }];
        }

        NSMutableDictionary *d = [@{
            @"threadId": item.threadId ?: @"",
            @"senderName": item.senderName ?: @"Messenger",
            @"unreadCount": @(item.unreadCount),
            @"hasRealAvatar": @(item.hasRealAvatar),
            @"messages": msgs
        } mutableCopy];

        if (item.hasRealAvatar && item.avatar) {
            NSData *imgData = UIImageJPEGRepresentation(item.avatar, 0.8);
            if (imgData && imgData.length < 300000) {
                d[@"avatarData"] = imgData;
            }
        }
        [serialized addObject:d];
    }

    [self.historyDefaults setObject:serialized forKey:kMCHHistoryKey];
    [self.historyDefaults synchronize];
}

#pragma mark - Debug snapshot

- (void)recordDebugInfoForRequest:(NCNotificationRequest *)request avatarSource:(NSString *)source {
    @try {
        id content = request.content;
        id comm = MCHSafeValueForKey(content, @"communicationContext");
        UNNotificationContent *unContent = request.userNotification.request.content;
        if (!comm) comm = MCHSafeValueForKey(unContent, @"communicationContext");
        id sender = MCHSafeValueForKey(comm, @"sender");
        id senderImg = MCHSafeValueForKey(sender, @"image");
        if (!senderImg) senderImg = MCHSafeValueForKey(comm, @"senderImage");
        id supp = request.supplementaryActions;
        NSArray *flatActions = MCHFlattenActions(supp);
        NSMutableArray *actionDescs = [NSMutableArray array];
        for (NCNotificationAction *a in flatActions) {
            id runner = MCHSafeValueForKey(a, @"actionRunner");
            [actionDescs addObject:@{
                @"id": [a.identifier description] ?: @"",
                @"title": [a.title description] ?: @"",
                @"behavior": @([a respondsToSelector:@selector(behavior)] ? a.behavior : 999),
                @"runnerClass": runner ? NSStringFromClass([runner class]) : @"nil",
                @"runnerExecSel": @([runner respondsToSelector:@selector(executeAction:fromOrigin:endpoint:withParameters:completion:)])
            }];
        }

        NSDictionary *unUserInfo = unContent.userInfo;
        NSDictionary *ctxUserInfo = request.context[@"userInfo"];
        NSDictionary *info = @{
            @"timestamp": [[NSDate date] description],
            @"avatarSource": source ?: @"none",
            @"contentClass": content ? NSStringFromClass([content class]) : @"nil",
            @"contentProps": MCHPropertyNames(content),
            @"commClass": comm ? NSStringFromClass([comm class]) : @"nil",
            @"commProps": MCHPropertyNames(comm),
            @"senderClass": sender ? NSStringFromClass([sender class]) : @"nil",
            @"senderProps": MCHPropertyNames(sender),
            @"senderImgClass": senderImg ? NSStringFromClass([senderImg class]) : @"nil",
            @"senderImgProps": MCHPropertyNames(senderImg),
            @"hasAttachmentImage": @(MCHSafeValueForKey(content, @"attachmentImage") != nil),
            @"iconsCount": @([(NSArray *)MCHSafeValueForKey(content, @"icons") count]),
            @"attachmentsCount": @(unContent.attachments.count),
            @"suppClass": supp ? NSStringFromClass([supp class]) : @"nil",
            @"actions": actionDescs,
            @"unUserInfoKeys": [unUserInfo isKindOfClass:[NSDictionary class]] ? unUserInfo.allKeys : @[],
            @"ctxUserInfoKeys": [ctxUserInfo isKindOfClass:[NSDictionary class]] ? ctxUserInfo.allKeys : @[],
            @"title": request.content.title ?: @"",
            @"threadId": request.threadIdentifier ?: @""
        };
        NSUserDefaults *dbg = [[NSUserDefaults alloc] initWithSuiteName:kMCHDebugSuiteName];
        [dbg setObject:info forKey:@"lastNotification"];
        [dbg synchronize];
    } @catch (__unused NSException *e) {
    }
}

#pragma mark - Window & Helpers

- (void)ensureWindow {
    if (!self.overlayWindow) {
        self.overlayWindow = [[MCHWindow alloc] initWithActiveScene];
    }
    if (self.overlayWindow.hidden) {
        self.overlayWindow.hidden = NO;
    }
}

- (NSString *)cleanSenderName:(NSString *)raw {
    NSString *s = [raw stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (s.length >= 2 && [s hasPrefix:@"["] && [s hasSuffix:@"]"]) {
        s = [[s substringWithRange:NSMakeRange(1, s.length - 2)] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    }
    return s.length > 0 ? s : @"Messenger";
}

- (NSString *)threadIdentifierForRequest:(NCNotificationRequest *)request {
    NSString *tid = nil;
    if (request.threadIdentifier.length > 0) {
        tid = request.threadIdentifier;
    } else {
        NSDictionary *userInfo = request.context[@"userInfo"];
        if ([userInfo isKindOfClass:[NSDictionary class]]) {
            id raw = userInfo[@"tid"] ?: userInfo[@"thread_id"] ?: userInfo[@"uid"];
            if (raw) tid = [NSString stringWithFormat:@"%@", raw];
        }
    }
    if ([tid hasPrefix:@"bg-"] && tid.length > 3) {
        tid = [tid substringFromIndex:3];
    }
    if (tid.length > 0) return tid;
    if (request.content.title.length > 0) return [self cleanSenderName:request.content.title];
    return request.notificationIdentifier ?: @"messenger-default";
}

- (UIImage *)lookupContactAvatarForName:(NSString *)name {
    if (name.length < 2) return nil;
    @try {
        if ([CNContactStore authorizationStatusForEntityType:CNEntityTypeContacts] != CNAuthorizationStatusAuthorized) {
            return nil;
        }
        CNContactStore *store = [[CNContactStore alloc] init];
        NSPredicate *pred = [CNContact predicateForContactsMatchingName:name];
        NSArray<CNContact *> *matches = [store unifiedContactsMatchingPredicate:pred
                                                                    keysToFetch:@[CNContactThumbnailImageDataKey, CNContactImageDataAvailableKey]
                                                                          error:nil];
        for (CNContact *c in matches) {
            if (c.imageDataAvailable && c.thumbnailImageData.length > 0) {
                UIImage *img = [UIImage imageWithData:c.thumbnailImageData];
                if (img && img.size.width > 10) return img;
            }
        }
    } @catch (__unused NSException *e) {}
    return nil;
}

- (UIImage *)extractAvatarFromRequest:(NCNotificationRequest *)request
                           senderName:(NSString *)senderName
                          outIsReal:(BOOL *)outIsReal
                          outSource:(NSString * __autoreleasing *)outSource {
    if (outIsReal) *outIsReal = NO;
    if (outSource) *outSource = @"fallback_monogram";

    UIImage *appIcon = request.content.icon;

    // 1. iOS 15/16 Communication Notification sender avatar (NCNotificationContent or UNNotificationContent)
    id commContexts = @[
        MCHSafeValueForKey(request.content, @"communicationContext") ?: [NSNull null],
        MCHSafeValueForKey(request.userNotification.request.content, @"communicationContext") ?: [NSNull null]
    ];
    for (id comm in commContexts) {
        if (comm == [NSNull null]) continue;
        id sender = MCHSafeValueForKey(comm, @"sender");
        if (sender) {
            UIImage *img = MCHImageFromObject(sender, 0);
            if (img && !MCHIsAppLogoLikeImage(img, appIcon)) {
                if (outIsReal) *outIsReal = YES;
                if (outSource) *outSource = @"communicationContext.sender";
                return img;
            }
        }
        UIImage *commImg = MCHImageFromObject(comm, 0);
        if (commImg && !MCHIsAppLogoLikeImage(commImg, appIcon)) {
            if (outIsReal) *outIsReal = YES;
            if (outSource) *outSource = @"communicationContext";
            return commImg;
        }
        id recipients = MCHSafeValueForKey(comm, @"recipients");
        if ([recipients isKindOfClass:[NSArray class]]) {
            for (id r in (NSArray *)recipients) {
                UIImage *rImg = MCHImageFromObject(r, 0);
                if (rImg && !MCHIsAppLogoLikeImage(rImg, appIcon)) {
                    if (outIsReal) *outIsReal = YES;
                    if (outSource) *outSource = @"communicationContext.recipient";
                    return rImg;
                }
            }
        }
    }

    // 2. attachmentImage on NCNotificationContent
    UIImage *attImg = MCHSafeValueForKey(request.content, @"attachmentImage");
    if ([attImg isKindOfClass:[UIImage class]] && attImg.size.width > 1 && !MCHIsAppLogoLikeImage(attImg, appIcon)) {
        if (outIsReal) *outIsReal = YES;
        if (outSource) *outSource = @"content.attachmentImage";
        return attImg;
    }

    // 3. UNNotificationAttachment files (Messenger sometimes attaches sender photo)
    NSArray<UNNotificationAttachment *> *attachments = request.userNotification.request.content.attachments;
    for (UNNotificationAttachment *attachment in attachments) {
        UIImage *img = MCHImageFromObject(attachment.URL, 0);
        if (img && !MCHIsAppLogoLikeImage(img, appIcon)) {
            if (outIsReal) *outIsReal = YES;
            if (outSource) *outSource = @"unNotification.attachment";
            return img;
        }
    }

    // 4. content.icons (skipping the Messenger app icon itself)
    NSArray *icons = MCHSafeValueForKey(request.content, @"icons");
    if ([icons isKindOfClass:[NSArray class]]) {
        for (id obj in icons) {
            UIImage *img = MCHImageFromObject(obj, 0);
            if (img && !MCHIsAppLogoLikeImage(img, appIcon)) {
                if (outIsReal) *outIsReal = YES;
                if (outSource) *outSource = @"content.icons";
                return img;
            }
        }
    }

    // 5. iOS Contacts photo match (when authorized)
    UIImage *contactImg = [self lookupContactAvatarForName:senderName];
    if (contactImg) {
        if (outIsReal) *outIsReal = YES;
        if (outSource) *outSource = @"CNContactStore";
        return contactImg;
    }

    // 6. Fallback to clean colored monogram (NEVER use the static Messenger app icon!)
    return [self fallbackAvatarForName:senderName];
}

- (void)tryAsyncAvatarFetchForRequest:(NCNotificationRequest *)request thread:(MCHThreadItem *)thread {
    if (thread.hasRealAvatar) return;

    NSURL *url = MCHFindAvatarURLInDict(request.userNotification.request.content.userInfo, 0);
    if (!url) url = MCHFindAvatarURLInDict(request.context, 0);
    if (!url) return;

    NSURLSessionDataTask *task = [[NSURLSession sharedSession] dataTaskWithURL:url
                                                             completionHandler:^(NSData *data, NSURLResponse *resp, NSError *error) {
        if (error || !data) return;
        UIImage *img = [UIImage imageWithData:data];
        if (!img || img.size.width < 10) return;

        dispatch_async(dispatch_get_main_queue(), ^{
            thread.avatar = img;
            thread.hasRealAvatar = YES;
            [self saveHistory];
            [self.overlayWindow reloadHeadsAnimated:NO];
        });
    }];
    [task resume];
}

- (UIImage *)fallbackAvatarForName:(NSString *)name {
    CGSize size = CGSizeMake(120, 120);
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:size];
    NSString *initial = name.length > 0 ? [[name substringToIndex:1] uppercaseString] : @"M";

    return [renderer imageWithActions:^(UIGraphicsImageRendererContext * _Nonnull context) {
        CGContextRef ctx = context.CGContext;
        NSArray<UIColor *> *palette = @[
            [UIColor colorWithRed:0.00 green:0.52 blue:1.00 alpha:1.0],
            [UIColor colorWithRed:0.46 green:0.25 blue:0.95 alpha:1.0],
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

#pragma mark - Notification Handling

- (void)handleNotificationRequest:(NCNotificationRequest *)request
                   fromDispatcher:(NCNotificationDispatcher *)dispatcher {
    MCHPreferences *prefs = [MCHPreferences sharedPreferences];
    if (!prefs.enabled) {
        return;
    }

    NSString *rawTid = request.threadIdentifier ?: @"";
    NSString *sender = [self cleanSenderName:request.content.title];
    if (prefs.ignoreNonMessageAlerts) {
        if ([rawTid hasPrefix:@"req-"] || [sender.lowercaseString isEqualToString:@"friend request"]) {
            return;
        }
    }

    NSString *threadId = [self threadIdentifierForRequest:request];
    BOOL isBgUpdate = [rawTid hasPrefix:@"bg-"];
    NSString *messageText = request.content.message.length > 0 ? request.content.message : @"New message";
    if (request.content.subtitle.length > 0) {
        messageText = [NSString stringWithFormat:@"%@: %@", request.content.subtitle, messageText];
    }

    dispatch_async(dispatch_get_main_queue(), ^{
        [self ensureWindow];

        BOOL isRealAvatar = NO;
        NSString *avatarSource = nil;
        UIImage *avatar = [self extractAvatarFromRequest:request senderName:sender outIsReal:&isRealAvatar outSource:&avatarSource];
        [self recordDebugInfoForRequest:request avatarSource:avatarSource];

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
            existing.avatar = avatar;
            existing.hasRealAvatar = isRealAvatar;
            [self.threads insertObject:existing atIndex:0];

            NSInteger maxHeads = [[MCHPreferences sharedPreferences] maxHeads];
            while ((NSInteger)self.threads.count > maxHeads) {
                [self.threads removeLastObject];
            }
        } else {
            existing.senderName = sender;
            if (isRealAvatar || !existing.hasRealAvatar) {
                existing.avatar = avatar;
                existing.hasRealAvatar = isRealAvatar;
            }
            [self.threads removeObject:existing];
            [self.threads insertObject:existing atIndex:0];
        }

        if (!existing.hasRealAvatar) {
            [self tryAsyncAvatarFetchForRequest:request thread:existing];
        }

        // Never let a silent bg- update (0 actions) overwrite a replyable notification request
        NSArray<NCNotificationAction *> *newActions = MCHFlattenActions(request.supplementaryActions);
        if (!existing.latestRequest || !isBgUpdate || newActions.count > 0) {
            existing.latestRequest = request;
            existing.dispatcher = dispatcher;
        }

        // Avoid duplicating identical messages from modifyNotificationWithRequest:
        MCHMessageEntry *last = existing.messages.lastObject;
        BOOL isDuplicate = (last && !last.isFromMe &&
                            [last.text isEqualToString:messageText] &&
                            fabs([last.timestamp timeIntervalSinceNow]) < 3.0);
        if (!isDuplicate) {
            if (![self.activeThreadId isEqualToString:existing.threadId]) {
                existing.unreadCount += 1;
            }
            MCHMessageEntry *entry = [[MCHMessageEntry alloc] init];
            entry.text = messageText;
            entry.timestamp = [NSDate date];
            entry.isFromMe = NO;
            [existing.messages addObject:entry];
            if (existing.messages.count > 50) {
                [existing.messages removeObjectAtIndex:0];
            }
        }

        [self saveHistory];
        [self.overlayWindow reloadHeadsAnimated:YES];
    });
}

- (void)withdrawNotificationWithRequest:(NCNotificationRequest *)request {
    NSString *threadId = [self threadIdentifierForRequest:request];
    dispatch_async(dispatch_get_main_queue(), ^{
        for (MCHThreadItem *item in self.threads) {
            if ([item.threadId isEqualToString:threadId]) {
                item.unreadCount = 0;
                [self saveHistory];
                [self.overlayWindow reloadHeadsAnimated:NO];
                break;
            }
        }
    });
}

#pragma mark - Quick Reply & Actions

- (void)appendLocalMessage:(NSString *)text isFromMe:(BOOL)isFromMe toThread:(MCHThreadItem *)thread {
    MCHMessageEntry *msg = [[MCHMessageEntry alloc] init];
    msg.text = text;
    msg.timestamp = [NSDate date];
    msg.isFromMe = isFromMe;
    [thread.messages addObject:msg];
    if (thread.messages.count > 50) {
        [thread.messages removeObjectAtIndex:0];
    }
    thread.unreadCount = 0;
    [self saveHistory];
    [self.overlayWindow reloadActivePanel];
}

- (void)sendReply:(NSString *)text
        forThread:(MCHThreadItem *)thread
       completion:(void (^)(BOOL success, NSString *errorMessage))completion {
    NSString *trimmed = [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmed.length == 0 || !thread) {
        if (completion) completion(NO, nil);
        return;
    }

    // Handle test bubble cleanly
    if ([thread.threadId isEqualToString:@"mch-test-thread"]) {
        [self appendLocalMessage:trimmed isFromMe:YES toThread:thread];
        if (completion) completion(YES, nil);
        return;
    }

    if (!thread.latestRequest) {
        if (completion) completion(NO, @"No active reply token — switch to Live or tap Open");
        return;
    }

    @try {
        NSArray<NCNotificationAction *> *actions = MCHFlattenActions(thread.latestRequest.supplementaryActions);
        NCNotificationAction *replyAction = nil;
        for (NCNotificationAction *action in actions) {
            BOOL isTextInput = ([action respondsToSelector:@selector(behavior)] && action.behavior == 1);
            NSString *ident = [action respondsToSelector:@selector(identifier)] ? action.identifier.lowercaseString : @"";
            NSString *title = [action respondsToSelector:@selector(title)] ? action.title.lowercaseString : @"";
            if (isTextInput || [ident containsString:@"reply"] || [title containsString:@"reply"]) {
                replyAction = action;
                break;
            }
        }

        if (!replyAction) {
            if (completion) completion(NO, @"Quick reply used up — switch to Live to keep texting!");
            return;
        }

        NSDictionary *params = @{
            @"UIUserNotificationActionResponseTypedTextKey": trimmed,
            @"NCNotificationActionDeferClearKey": @YES
        };

        // Preferred iOS 16 path: execute via actionRunner directly
        id<NCNotificationActionRunner> runner = MCHSafeValueForKey(replyAction, @"actionRunner");
        if (runner && [runner respondsToSelector:@selector(executeAction:fromOrigin:endpoint:withParameters:completion:)]) {
            [runner executeAction:replyAction
                       fromOrigin:@"BulletinDestinationBanner"
                         endpoint:nil
                   withParameters:params
                       completion:^(BOOL success) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    if (success) {
                        [self appendLocalMessage:trimmed isFromMe:YES toThread:thread];
                        if (completion) completion(YES, nil);
                    } else {
                        if (completion) completion(NO, @"iOS allows 1 quick reply per push — tap Live for unlimited chat!");
                    }
                });
            }];
            return;
        }

        // Fallback: dispatcher delegate
        id<NCNotificationDispatcherDelegate> delegate = thread.dispatcher.delegate;
        if (delegate && [delegate respondsToSelector:@selector(dispatcher:requestsExecutionOfAction:forNotificationRequest:withParameters:completion:)]) {
            [delegate dispatcher:thread.dispatcher
       requestsExecutionOfAction:replyAction
          forNotificationRequest:thread.latestRequest
                  withParameters:params
                      completion:^(BOOL success) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    if (success) {
                        [self appendLocalMessage:trimmed isFromMe:YES toThread:thread];
                        if (completion) completion(YES, nil);
                    } else {
                        if (completion) completion(NO, @"iOS allows 1 quick reply per push — tap Live for unlimited chat!");
                    }
                });
            }];
            return;
        }

        if (completion) completion(NO, @"Reply runner unavailable — tap Live or Open");
    } @catch (NSException *ex) {
        NSLog(@"[MCH] Exception during sendReply: %@", ex);
        if (completion) completion(NO, @"Quick reply failed — tap Live or Open");
    }
}

- (NSURL *)deepLinkURLForThread:(MCHThreadItem *)thread {
    if (!thread) return nil;
    NSURL *url = thread.latestRequest.defaultAction.launchURL;
    if (url) return url;
    if (thread.threadId.length == 0 || [thread.threadId isEqualToString:@"mch-test-thread"]) return nil;
    NSString *encodedId = [thread.threadId stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLPathAllowedCharacterSet]];
    return [NSURL URLWithString:[NSString stringWithFormat:@"fb-messenger://user-thread/%@", encodedId ?: @""]];
}

- (void)openThreadInMessenger:(MCHThreadItem *)thread {
    if (!thread) return;

    thread.unreadCount = 0;
    [self saveHistory];
    [self.overlayWindow collapseActivePanel];

    @try {
        NCNotificationAction *defaultAction = thread.latestRequest.defaultAction;
        id<NCNotificationActionRunner> runner = MCHSafeValueForKey(defaultAction, @"actionRunner");
        if (defaultAction && runner && [runner respondsToSelector:@selector(executeAction:fromOrigin:endpoint:withParameters:completion:)]) {
            [runner executeAction:defaultAction
                       fromOrigin:@"BulletinDestinationBanner"
                         endpoint:nil
                   withParameters:@{}
                       completion:nil];
            return;
        }
        if (defaultAction && thread.dispatcher.delegate &&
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
            return;
        }
    } @catch (NSException *ex) {
        NSLog(@"[MCH] Exception during openThreadInMessenger: %@", ex);
    }

    SpringBoard *sb = (SpringBoard *)[UIApplication sharedApplication];
    if ([sb respondsToSelector:@selector(launchApplicationWithIdentifier:suspended:)]) {
        [sb launchApplicationWithIdentifier:@"com.facebook.Messenger" suspended:NO];
    }
}

- (void)dismissThread:(MCHThreadItem *)thread {
    if (!thread) return;
    if ([self.activeThreadId isEqualToString:thread.threadId]) {
        self.activeThreadId = nil;
    }
    [self.threads removeObject:thread];
    [self saveHistory];
    [self.overlayWindow reloadHeadsAnimated:YES];

    if (self.threads.count == 0 && self.overlayWindow) {
        self.overlayWindow.hidden = YES;
    }
}

- (void)dismissAllThreads {
    self.activeThreadId = nil;
    [self.threads removeAllObjects];
    [self saveHistory];
    [self.overlayWindow reloadHeadsAnimated:YES];
    self.overlayWindow.hidden = YES;
}

- (void)updateAvatar:(UIImage *)avatar forThread:(MCHThreadItem *)thread {
    if (!avatar || !thread) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        thread.avatar = avatar;
        thread.hasRealAvatar = YES;
        [self saveHistory];
        [self.overlayWindow reloadHeadsAnimated:NO];
    });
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
            existing.hasRealAvatar = NO;
            [self.threads insertObject:existing atIndex:0];
        }
        existing.unreadCount += 1;

        MCHMessageEntry *entry = [[MCHMessageEntry alloc] init];
        entry.text = @"Hey! BubblePop is working on iOS 16.5.1!";
        entry.timestamp = [NSDate date];
        entry.isFromMe = NO;
        [existing.messages addObject:entry];

        [self saveHistory];
        [self.overlayWindow reloadHeadsAnimated:YES];
    });
}

@end
