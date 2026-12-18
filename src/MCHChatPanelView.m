#import "MCHChatPanelView.h"
#import "MCHManager.h"

@interface MCHChatPanelView () <UITableViewDataSource, UITableViewDelegate, UITextFieldDelegate>
@property (nonatomic, strong) MCHThreadItem *thread;
@property (nonatomic, strong) UIVisualEffectView *blurView;
@property (nonatomic, strong) UIImageView *headerAvatar;
@property (nonatomic, strong) UILabel *headerTitle;
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UITextField *inputField;
@property (nonatomic, strong) UIButton *sendButton;
@end

@implementation MCHChatPanelView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.layer.cornerRadius = 20.0;
        self.layer.shadowColor = [UIColor blackColor].CGColor;
        self.layer.shadowOffset = CGSizeMake(0, 10);
        self.layer.shadowOpacity = 0.28;
        self.layer.shadowRadius = 18.0;

        UIBlurEffect *blur = [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemChromeMaterial];
        _blurView = [[UIVisualEffectView alloc] initWithEffect:blur];
        _blurView.frame = self.bounds;
        _blurView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _blurView.layer.cornerRadius = 20.0;
        _blurView.clipsToBounds = YES;
        [self addSubview:_blurView];

        [self setupSubviews];
    }
    return self;
}

- (void)setupSubviews {
    UIView *content = self.blurView.contentView;
    CGFloat width = self.bounds.size.width;
    CGFloat height = self.bounds.size.height;

    // Header
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, width, 54)];
    header.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [content addSubview:header];

    _headerAvatar = [[UIImageView alloc] initWithFrame:CGRectMake(14, 11, 32, 32)];
    _headerAvatar.layer.cornerRadius = 16.0;
    _headerAvatar.clipsToBounds = YES;
    _headerAvatar.contentMode = UIViewContentModeScaleAspectFill;
    [header addSubview:_headerAvatar];

    _headerTitle = [[UILabel alloc] initWithFrame:CGRectMake(54, 10, width - 170, 34)];
    _headerTitle.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    _headerTitle.textColor = [UIColor labelColor];
    _headerTitle.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [header addSubview:_headerTitle];

    UIButton *openBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    openBtn.frame = CGRectMake(width - 110, 12, 62, 30);
    openBtn.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
    [openBtn setTitle:@"Open" forState:UIControlStateNormal];
    openBtn.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
    openBtn.backgroundColor = [UIColor colorWithRed:0.0 green:0.52 blue:1.0 alpha:0.14];
    [openBtn setTitleColor:[UIColor colorWithRed:0.0 green:0.52 blue:1.0 alpha:1.0] forState:UIControlStateNormal];
    openBtn.layer.cornerRadius = 15.0;
    [openBtn addTarget:self action:@selector(handleOpenTapped) forControlEvents:UIControlEventTouchUpInside];
    [header addSubview:openBtn];

    UIButton *closeBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    closeBtn.frame = CGRectMake(width - 42, 12, 30, 30);
    closeBtn.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
    [closeBtn setTitle:@"✕" forState:UIControlStateNormal];
    closeBtn.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightBold];
    [closeBtn setTitleColor:[UIColor secondaryLabelColor] forState:UIControlStateNormal];
    [closeBtn addTarget:self action:@selector(handleCloseTapped) forControlEvents:UIControlEventTouchUpInside];
    [header addSubview:closeBtn];

    UIView *divider = [[UIView alloc] initWithFrame:CGRectMake(0, 53.5, width, 0.5)];
    divider.backgroundColor = [UIColor separatorColor];
    divider.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [header addSubview:divider];

    // Composer bar
    CGFloat composerHeight = 52.0;
    UIView *composer = [[UIView alloc] initWithFrame:CGRectMake(0, height - composerHeight, width, composerHeight)];
    composer.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleTopMargin;
    [content addSubview:composer];

    UIView *composerDivider = [[UIView alloc] initWithFrame:CGRectMake(0, 0, width, 0.5)];
    composerDivider.backgroundColor = [UIColor separatorColor];
    composerDivider.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [composer addSubview:composerDivider];

    _inputField = [[UITextField alloc] initWithFrame:CGRectMake(12, 8, width - 78, 36)];
    _inputField.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    _inputField.placeholder = @"Reply...";
    _inputField.font = [UIFont systemFontOfSize:15];
    _inputField.backgroundColor = [UIColor secondarySystemBackgroundColor];
    _inputField.layer.cornerRadius = 18.0;
    _inputField.returnKeyType = UIReturnKeySend;
    _inputField.delegate = self;
    _inputField.leftView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 12, 36)];
    _inputField.leftViewMode = UITextFieldViewModeAlways;
    _inputField.rightView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 12, 36)];
    _inputField.rightViewMode = UITextFieldViewModeAlways;
    [composer addSubview:_inputField];

    _sendButton = [UIButton buttonWithType:UIButtonTypeSystem];
    _sendButton.frame = CGRectMake(width - 60, 8, 48, 36);
    _sendButton.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
    [_sendButton setTitle:@"Send" forState:UIControlStateNormal];
    _sendButton.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    [_sendButton setTitleColor:[UIColor colorWithRed:0.0 green:0.52 blue:1.0 alpha:1.0] forState:UIControlStateNormal];
    [_sendButton addTarget:self action:@selector(handleSendTapped) forControlEvents:UIControlEventTouchUpInside];
    [composer addSubview:_sendButton];

    // Messages table
    _tableView = [[UITableView alloc] initWithFrame:CGRectMake(0, 54, width, height - 54 - composerHeight) style:UITableViewStylePlain];
    _tableView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _tableView.backgroundColor = [UIColor clearColor];
    _tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    _tableView.dataSource = self;
    _tableView.delegate = self;
    _tableView.allowsSelection = NO;
    _tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeInteractive;
    [content addSubview:_tableView];
}

- (void)configureWithThread:(MCHThreadItem *)thread {
    self.thread = thread;
    self.headerAvatar.image = thread.avatar;
    self.headerTitle.text = thread.senderName ?: @"Messenger";
    [self reloadMessages];
}

- (void)reloadMessages {
    [self.tableView reloadData];
    NSInteger count = self.thread.messages.count;
    if (count > 0) {
        NSIndexPath *last = [NSIndexPath indexPathForRow:count - 1 inSection:0];
        [self.tableView scrollToRowAtIndexPath:last atScrollPosition:UITableViewScrollPositionBottom animated:NO];
    }
}

- (void)focusInput {
    [self.inputField becomeFirstResponder];
}

- (void)handleCloseTapped {
    [self.inputField resignFirstResponder];
    if (self.onClose) {
        self.onClose();
    }
}

- (void)handleOpenTapped {
    [self.inputField resignFirstResponder];
    if (self.onOpenInMessenger && self.thread) {
        self.onOpenInMessenger(self.thread);
    }
}

- (void)handleSendTapped {
    NSString *text = self.inputField.text;
    if (text.length == 0 || !self.thread) return;

    self.inputField.text = @"";
    if (self.onSendReply) {
        self.onSendReply(self.thread, text);
    }
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    [self handleSendTapped];
    return NO;
}

#pragma mark - UITableViewDataSource

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.thread.messages.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *cellId = @"MCHMsgCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:cellId];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:cellId];
        cell.backgroundColor = [UIColor clearColor];

        UIView *bubble = [[UIView alloc] init];
        bubble.tag = 100;
        bubble.layer.cornerRadius = 16.0;
        [cell.contentView addSubview:bubble];

        UILabel *label = [[UILabel alloc] init];
        label.tag = 101;
        label.numberOfLines = 0;
        label.font = [UIFont systemFontOfSize:15];
        [bubble addSubview:label];
    }

    MCHMessageEntry *entry = self.thread.messages[indexPath.row];
    UIView *bubble = [cell.contentView viewWithTag:100];
    UILabel *label = (UILabel *)[bubble viewWithTag:101];

    CGFloat maxBubbleWidth = tableView.bounds.size.width * 0.74;
    label.text = entry.text;
    CGSize textSize = [label sizeThatFits:CGSizeMake(maxBubbleWidth - 24, CGFLOAT_MAX)];
    CGFloat bubbleW = MAX(36.0, textSize.width + 24.0);
    CGFloat bubbleH = MAX(34.0, textSize.height + 16.0);

    if (entry.isFromMe) {
        bubble.backgroundColor = [UIColor colorWithRed:0.0 green:0.52 blue:1.0 alpha:1.0];
        label.textColor = [UIColor whiteColor];
        bubble.frame = CGRectMake(tableView.bounds.size.width - bubbleW - 14, 4, bubbleW, bubbleH);
    } else {
        bubble.backgroundColor = [UIColor secondarySystemFillColor];
        label.textColor = [UIColor labelColor];
        bubble.frame = CGRectMake(14, 4, bubbleW, bubbleH);
    }
    label.frame = CGRectMake(12, 8, bubbleW - 24, bubbleH - 16);

    return cell;
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    MCHMessageEntry *entry = self.thread.messages[indexPath.row];
    CGFloat maxBubbleWidth = tableView.bounds.size.width * 0.74;
    CGRect rect = [entry.text boundingRectWithSize:CGSizeMake(maxBubbleWidth - 24, CGFLOAT_MAX)
                                           options:NSStringDrawingUsesLineFragmentOrigin
                                        attributes:@{NSFontAttributeName: [UIFont systemFontOfSize:15]}
                                           context:nil];
    return MAX(34.0, ceil(rect.size.height) + 16.0) + 8.0;
}

@end
