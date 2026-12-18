#import <UIKit/UIKit.h>

@class MCHThreadItem;

@interface MCHChatPanelView : UIView

@property (nonatomic, strong, readonly) MCHThreadItem *thread;
@property (nonatomic, assign, readonly) BOOL liveMode;

@property (nonatomic, copy) void (^onClose)(void);
@property (nonatomic, copy) void (^onOpenInMessenger)(MCHThreadItem *thread);
@property (nonatomic, copy) void (^onSendReply)(MCHThreadItem *thread, NSString *text);
@property (nonatomic, copy) void (^onModeChanged)(BOOL liveMode);
@property (nonatomic, copy) void (^onAvatarCaptured)(MCHThreadItem *thread, UIImage *avatar);

- (instancetype)initWithFrame:(CGRect)frame;
- (void)configureWithThread:(MCHThreadItem *)thread liveMode:(BOOL)liveMode deepLinkURL:(NSURL *)url;
- (void)reloadMessages;
- (void)showStatusBanner:(NSString *)message;
- (void)teardownLiveHost:(BOOL)openFullscreen;
- (void)focusInput;

@end
