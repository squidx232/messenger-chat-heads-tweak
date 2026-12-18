#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import "MCHPrivateHeaders.h"

@interface MCHMessageEntry : NSObject
@property (nonatomic, copy) NSString *text;
@property (nonatomic, strong) NSDate *timestamp;
@property (nonatomic, assign) BOOL isFromMe;
@end

@interface MCHThreadItem : NSObject
@property (nonatomic, copy) NSString *threadId;
@property (nonatomic, copy) NSString *senderName;
@property (nonatomic, strong) UIImage *avatar;
@property (nonatomic, assign) BOOL hasRealAvatar;
@property (nonatomic, assign) NSInteger unreadCount;
@property (nonatomic, strong) NSMutableArray<MCHMessageEntry *> *messages;
@property (nonatomic, strong) NCNotificationRequest *latestRequest;
@property (nonatomic, weak) NCNotificationDispatcher *dispatcher;
@end

@interface MCHManager : NSObject

@property (nonatomic, strong, readonly) NSMutableArray<MCHThreadItem *> *threads;
@property (nonatomic, copy) NSString *activeThreadId;

+ (instancetype)sharedManager;

- (void)handleNotificationRequest:(NCNotificationRequest *)request
                   fromDispatcher:(NCNotificationDispatcher *)dispatcher;
- (void)withdrawNotificationWithRequest:(NCNotificationRequest *)request;

- (void)sendReply:(NSString *)text
        forThread:(MCHThreadItem *)thread
       completion:(void (^)(BOOL success, NSString *errorMessage))completion;
- (NSURL *)deepLinkURLForThread:(MCHThreadItem *)thread;
- (void)openThreadInMessenger:(MCHThreadItem *)thread;
- (void)dismissThread:(MCHThreadItem *)thread;
- (void)dismissAllThreads;
- (void)spawnTestThread;
- (void)updateAvatar:(UIImage *)avatar forThread:(MCHThreadItem *)thread;

- (UIImage *)fallbackAvatarForName:(NSString *)name;

@end
