#import <UIKit/UIKit.h>

@class MCHThreadItem;

@interface MCHChatPanelView : UIView

@property (nonatomic, strong, readonly) MCHThreadItem *thread;

@property (nonatomic, copy) void (^onClose)(void);
@property (nonatomic, copy) void (^onOpenInMessenger)(MCHThreadItem *thread);
@property (nonatomic, copy) void (^onSendReply)(MCHThreadItem *thread, NSString *text);

- (instancetype)initWithFrame:(CGRect)frame;
- (void)configureWithThread:(MCHThreadItem *)thread;
- (void)reloadMessages;
- (void)focusInput;

@end
