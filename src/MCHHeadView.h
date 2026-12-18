#import <UIKit/UIKit.h>

@class MCHThreadItem;

@interface MCHHeadView : UIView

@property (nonatomic, strong) MCHThreadItem *thread;
@property (nonatomic, assign) BOOL selectedState;

@property (nonatomic, copy) void (^onTap)(MCHHeadView *headView);
@property (nonatomic, copy) void (^onDragBegan)(MCHHeadView *headView, CGPoint centerInSuperview);
@property (nonatomic, copy) void (^onDragChanged)(MCHHeadView *headView, CGPoint centerInSuperview);
@property (nonatomic, copy) void (^onDragEnded)(MCHHeadView *headView, CGPoint centerInSuperview, CGPoint velocity);

- (instancetype)initWithThread:(MCHThreadItem *)thread size:(CGFloat)size;
- (void)updateWithThread:(MCHThreadItem *)thread;
- (void)pulse;

@end
