#import <UIKit/UIKit.h>
#import <UserNotifications/UserNotifications.h>

@interface NCNotificationContent : NSObject
@property (nonatomic, readonly, copy) NSString *title;
@property (nonatomic, readonly, copy) NSString *subtitle;
@property (nonatomic, readonly, copy) NSString *message;
@property (nonatomic, readonly) UIImage *icon;
@property (nonatomic, readonly) UIImage *attachmentImage;
@end

@interface NCNotificationAction : NSObject
@property (nonatomic, readonly, copy) NSString *identifier;
@property (nonatomic, readonly, copy) NSString *title;
@property (nonatomic, readonly) NSUInteger activationMode;
@property (nonatomic, readonly) NSUInteger behavior;
@property (nonatomic, readonly, copy) NSURL *launchURL;
@end

@interface NCNotificationRequest : NSObject
@property (nonatomic, readonly, copy) NSString *sectionIdentifier;
@property (nonatomic, readonly, copy) NSString *notificationIdentifier;
@property (nonatomic, readonly, copy) NSString *threadIdentifier;
@property (nonatomic, readonly) NCNotificationContent *content;
@property (nonatomic, readonly) NCNotificationAction *defaultAction;
@property (nonatomic, readonly, copy) NSArray<NCNotificationAction *> *supplementaryActions;
@property (nonatomic, readonly, copy) NSDictionary *context;
@property (nonatomic, readonly) UNNotification *userNotification;
@end

@protocol NCNotificationDispatcherDelegate <NSObject>
@optional
- (void)dispatcher:(id)dispatcher
    requestsExecutionOfAction:(NCNotificationAction *)action
       forNotificationRequest:(NCNotificationRequest *)request
               withParameters:(NSDictionary *)parameters
                   completion:(void (^)(BOOL success))completion;
@end

@interface NCNotificationDispatcher : NSObject
@property (nonatomic, weak) id<NCNotificationDispatcherDelegate> delegate;
- (void)postNotificationWithRequest:(NCNotificationRequest *)request;
- (void)modifyNotificationWithRequest:(NCNotificationRequest *)request;
- (void)withdrawNotificationWithRequest:(NCNotificationRequest *)request;
@end

@interface SpringBoard : UIApplication
- (BOOL)launchApplicationWithIdentifier:(NSString *)identifier suspended:(BOOL)suspended;
@end
