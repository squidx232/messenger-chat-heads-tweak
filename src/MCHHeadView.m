#import "MCHHeadView.h"
#import "MCHManager.h"
#import "MCHPreferences.h"

@interface MCHHeadView ()
@property (nonatomic, strong) UIImageView *avatarView;
@property (nonatomic, strong) UILabel *badgeLabel;
@property (nonatomic, strong) UIView *selectionRing;
@property (nonatomic, assign) CGPoint dragStartCenter;
@end

@implementation MCHHeadView

- (instancetype)initWithThread:(MCHThreadItem *)thread size:(CGFloat)size {
    self = [super initWithFrame:CGRectMake(0, 0, size, size)];
    if (self) {
        _thread = thread;
        self.backgroundColor = [UIColor clearColor];

        self.layer.shadowColor = [UIColor blackColor].CGColor;
        self.layer.shadowOffset = CGSizeMake(0, 4);
        self.layer.shadowOpacity = 0.28;
        self.layer.shadowRadius = 7.0;

        _selectionRing = [[UIView alloc] initWithFrame:CGRectInset(self.bounds, -3, -3)];
        _selectionRing.layer.cornerRadius = (size + 6.0) / 2.0;
        _selectionRing.layer.borderWidth = 2.5;
        _selectionRing.layer.borderColor = [UIColor colorWithRed:0.0 green:0.52 blue:1.0 alpha:1.0].CGColor;
        _selectionRing.alpha = 0.0;
        _selectionRing.userInteractionEnabled = NO;
        [self addSubview:_selectionRing];

        _avatarView = [[UIImageView alloc] initWithFrame:self.bounds];
        _avatarView.contentMode = UIViewContentModeScaleAspectFill;
        _avatarView.clipsToBounds = YES;
        _avatarView.layer.cornerRadius = size / 2.0;
        _avatarView.layer.borderWidth = 2.0;
        _avatarView.layer.borderColor = [UIColor whiteColor].CGColor;
        [self addSubview:_avatarView];

        CGFloat badgeSize = 20.0;
        _badgeLabel = [[UILabel alloc] initWithFrame:CGRectMake(size - badgeSize + 2, -2, badgeSize, badgeSize)];
        _badgeLabel.backgroundColor = [UIColor systemRedColor];
        _badgeLabel.textColor = [UIColor whiteColor];
        _badgeLabel.font = [UIFont systemFontOfSize:11 weight:UIFontWeightBold];
        _badgeLabel.textAlignment = NSTextAlignmentCenter;
        _badgeLabel.layer.cornerRadius = badgeSize / 2.0;
        _badgeLabel.clipsToBounds = YES;
        _badgeLabel.layer.borderWidth = 1.5;
        _badgeLabel.layer.borderColor = [UIColor whiteColor].CGColor;
        [self addSubview:_badgeLabel];

        UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleTap:)];
        [self addGestureRecognizer:tap];

        UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handlePan:)];
        [self addGestureRecognizer:pan];

        [self updateWithThread:thread];
    }
    return self;
}

- (void)updateWithThread:(MCHThreadItem *)thread {
    self.thread = thread;
    self.avatarView.image = thread.avatar;

    BOOL showBadge = [[MCHPreferences sharedPreferences] showUnreadBadge] && thread.unreadCount > 0;
    self.badgeLabel.hidden = !showBadge;
    if (showBadge) {
        self.badgeLabel.text = thread.unreadCount > 99 ? @"99+" : [NSString stringWithFormat:@"%ld", (long)thread.unreadCount];
        CGFloat minWidth = 20.0;
        CGFloat textWidth = [self.badgeLabel.text sizeWithAttributes:@{NSFontAttributeName: self.badgeLabel.font}].width + 10.0;
        CGFloat w = MAX(minWidth, textWidth);
        self.badgeLabel.frame = CGRectMake(self.bounds.size.width - w + 3, -2, w, minWidth);
    }
}

- (void)setSelectedState:(BOOL)selectedState {
    _selectedState = selectedState;
    [UIView animateWithDuration:0.2 animations:^{
        self.selectionRing.alpha = selectedState ? 1.0 : 0.0;
    }];
}

- (void)pulse {
    [UIView animateWithDuration:0.15 animations:^{
        self.transform = CGAffineTransformMakeScale(1.14, 1.14);
    } completion:^(BOOL finished) {
        [UIView animateWithDuration:0.25 delay:0 usingSpringWithDamping:0.55 initialSpringVelocity:0.8 options:0 animations:^{
            self.transform = CGAffineTransformIdentity;
        } completion:nil];
    }];
}

- (void)handleTap:(UITapGestureRecognizer *)tap {
    if (self.onTap) {
        self.onTap(self);
    }
}

- (void)handlePan:(UIPanGestureRecognizer *)pan {
    UIView *superview = self.superview;
    if (!superview) return;

    CGPoint translation = [pan translationInView:superview];

    switch (pan.state) {
        case UIGestureRecognizerStateBegan: {
            self.dragStartCenter = self.center;
            [UIView animateWithDuration:0.12 animations:^{
                self.transform = CGAffineTransformMakeScale(1.08, 1.08);
            }];
            if (self.onDragBegan) {
                self.onDragBegan(self, self.center);
            }
            break;
        }
        case UIGestureRecognizerStateChanged: {
            CGPoint newCenter = CGPointMake(self.dragStartCenter.x + translation.x,
                                            self.dragStartCenter.y + translation.y);
            self.center = newCenter;
            if (self.onDragChanged) {
                self.onDragChanged(self, newCenter);
            }
            break;
        }
        case UIGestureRecognizerStateEnded:
        case UIGestureRecognizerStateCancelled: {
            [UIView animateWithDuration:0.15 animations:^{
                self.transform = CGAffineTransformIdentity;
            }];
            CGPoint velocity = [pan velocityInView:superview];
            if (self.onDragEnded) {
                self.onDragEnded(self, self.center, velocity);
            }
            break;
        }
        default:
            break;
    }
}

@end
