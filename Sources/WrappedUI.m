#import "Wrapped.h"
#import "WrappedUtil.h"
#import "WrappedViews.h"
#import <QuartzCore/QuartzCore.h>

static UIButton *WrappedPillButton(NSString *title, UIColor *background, UIColor *foreground, CGFloat fontSize)
{
    UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
    [button setTitle:title forState:UIControlStateNormal];
    [button setTitleColor:foreground forState:UIControlStateNormal];
    button.titleLabel.font = WrappedFont(fontSize, UIFontWeightSemibold);
    button.backgroundColor = background;
    button.layer.cornerRadius = 18.0;
    button.layer.masksToBounds = YES;
    button.contentEdgeInsets = UIEdgeInsetsMake(0.0, 14.0, 0.0, 14.0);
    return button;
}

static NSString *WrappedNiceDate(int64_t timestamp)
{
    static NSDateFormatter *formatter;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        formatter = [[NSDateFormatter alloc] init];
        formatter.locale = [NSLocale localeWithLocaleIdentifier:@"zh_CN"];
        formatter.dateFormat = @"M 月 d 日 HH:mm";
    });
    NSDate *date = [NSDate dateWithTimeIntervalSince1970:(NSTimeInterval)timestamp];
    return [formatter stringFromDate:date] ?: WrappedDateStringFromTimestamp(timestamp, YES);
}

static NSArray<NSString *> *WrappedMonthLabels(void)
{
    NSMutableArray<NSString *> *labels = [NSMutableArray arrayWithCapacity:12];
    for (int i = 1; i <= 12; i++) [labels addObject:[NSString stringWithFormat:@"%d", i]];
    return labels.copy;
}

static NSArray<NSString *> *WrappedHourLabels(void)
{
    NSMutableArray<NSString *> *labels = [NSMutableArray arrayWithCapacity:24];
    for (int i = 0; i < 24; i++) {
        BOOL show = (i == 0 || i == 3 || i == 6 || i == 9 || i == 12 || i == 15 || i == 18 || i == 21 || i == 23);
        [labels addObject:show ? [NSString stringWithFormat:@"%d", i] : @""];
    }
    return labels.copy;
}

static NSInteger WrappedIndexOfMaximum(NSArray<NSNumber *> *values)
{
    NSInteger best = -1;
    int64_t bestValue = 0;
    for (NSUInteger i = 0; i < values.count; i++) {
        int64_t value = [values[i] longLongValue];
        if (value > bestValue) { bestValue = value; best = (NSInteger)i; }
    }
    return best;
}

#pragma mark - Passthrough + floating ball

@interface WrappedPassthroughView : UIView
@end
@implementation WrappedPassthroughView
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event
{
    UIView *view = [super hitTest:point withEvent:event];
    return view == self ? nil : view;
}
@end

@interface WrappedFloatingBall : UIView
@property (nonatomic, copy) void (^onTap)(void);
@property (nonatomic, copy) void (^onLongPress)(void);
@end
@implementation WrappedFloatingBall
- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (!self) return nil;
    self.backgroundColor = WrappedColor(0x131B18);
    self.layer.cornerRadius = 27.0;
    self.layer.borderWidth = 1.5;
    self.layer.borderColor = WrappedColorAlpha(WRAPPED_COLOR_GREEN, 0.9).CGColor;
    self.layer.shadowColor = UIColor.blackColor.CGColor;
    self.layer.shadowOpacity = 0.38;
    self.layer.shadowRadius = 10.0;
    self.layer.shadowOffset = CGSizeMake(0.0, 4.0);
    self.layer.masksToBounds = NO;
    self.isAccessibilityElement = YES;
    self.accessibilityLabel = @"微信年鉴";

    UILabel *label = WrappedLabel(@"年报", WrappedFont(16.0, UIFontWeightHeavy), WrappedColor(WRAPPED_COLOR_TEXT));
    label.textAlignment = NSTextAlignmentCenter;
    label.userInteractionEnabled = NO;
    label.translatesAutoresizingMaskIntoConstraints = NO;
    [self addSubview:label];
    [NSLayoutConstraint activateConstraints:@[
        [label.centerXAnchor constraintEqualToAnchor:self.centerXAnchor],
        [label.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
    ]];

    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleTap)];
    UILongPressGestureRecognizer *press = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(handleLongPress)];
    press.minimumPressDuration = 0.55;
    [self addGestureRecognizer:tap];
    [self addGestureRecognizer:press];
    return self;
}
- (void)handleTap
{
    if (self.onTap) self.onTap();
}
- (void)handleLongPress
{
    if (self.onLongPress) self.onLongPress();
}
@end

#pragma mark - Diagnostics

@interface WrappedDiagnosticsViewController : UIViewController
@property (nonatomic, copy, nullable) void (^onClose)(void);
@property (nonatomic, strong) UITextView *textView;
@property (nonatomic, strong) UIActivityIndicatorView *spinner;
@property (nonatomic, strong) UILabel *hintLabel;
@property (nonatomic, strong) UIButton *clipboardButton;
@property (nonatomic, copy) NSString *probeText;
@end

@implementation WrappedDiagnosticsViewController

- (void)viewDidLoad
{
    [super viewDidLoad];
    self.view.backgroundColor = WrappedColor(WRAPPED_COLOR_BG);
    self.modalPresentationStyle = UIModalPresentationFullScreen;
    self.modalPresentationCapturesStatusBarAppearance = YES;

    UIButton *close = [UIButton buttonWithType:UIButtonTypeSystem];
    [close setTitle:@"✕" forState:UIControlStateNormal];
    close.titleLabel.font = WrappedFont(17.0, UIFontWeightSemibold);
    [close setTitleColor:WrappedColor(WRAPPED_COLOR_TEXT) forState:UIControlStateNormal];
    close.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.08];
    close.layer.cornerRadius = 18.0;
    close.tag = 1001;
    [close addTarget:self action:@selector(closeTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:close];

    UILabel *title = WrappedLabel(@"诊断信息", WrappedFont(17.0, UIFontWeightSemibold), WrappedColor(WRAPPED_COLOR_TEXT));
    title.textAlignment = NSTextAlignmentCenter;
    title.tag = 1002;
    [self.view addSubview:title];

    _clipboardButton = WrappedPillButton(@"复制", [UIColor colorWithWhite:1.0 alpha:0.08], WrappedColor(WRAPPED_COLOR_GREEN), 13.0);
    [_clipboardButton addTarget:self action:@selector(copyTapped) forControlEvents:UIControlEventTouchUpInside];
    _clipboardButton.tag = 1003;
    _clipboardButton.enabled = NO;
    [self.view addSubview:_clipboardButton];

    _textView = [[UITextView alloc] initWithFrame:CGRectZero];
    _textView.backgroundColor = WrappedColor(WRAPPED_COLOR_CARD);
    _textView.textColor = WrappedColor(WRAPPED_COLOR_TEXT);
    _textView.font = WrappedMonoFont(11.0, UIFontWeightRegular);
    _textView.editable = NO;
    _textView.selectable = YES;
    _textView.textContainerInset = UIEdgeInsetsMake(14.0, 12.0, 14.0, 12.0);
    _textView.layer.cornerRadius = 18.0;
    _textView.layer.masksToBounds = YES;
    _textView.tag = 1004;
    [self.view addSubview:_textView];

    _spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    _spinner.color = WrappedColor(WRAPPED_COLOR_GREEN);
    _spinner.tag = 1005;
    [self.view addSubview:_spinner];
    [_spinner startAnimating];
    _hintLabel = WrappedLabel(@"正在生成诊断信息…", WrappedFont(13.0, UIFontWeightRegular), WrappedColor(WRAPPED_COLOR_SECONDARY));
    _hintLabel.textAlignment = NSTextAlignmentCenter;
    _hintLabel.tag = 1006;
    [self.view addSubview:_hintLabel];

    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSString *probe = [WrappedStats probeText];
        NSString *path = [WrappedStats probePath];
        [probe writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:nil];
        dispatch_async(dispatch_get_main_queue(), ^{
            self.probeText = probe;
            self.textView.text = probe;
            self.clipboardButton.enabled = YES;
            self.hintLabel.hidden = YES;
            [self.spinner stopAnimating];
        });
    });
}

- (UIStatusBarStyle)preferredStatusBarStyle
{
    return UIStatusBarStyleLightContent;
}

- (void)viewDidLayoutSubviews
{
    [super viewDidLayoutSubviews];
    UIEdgeInsets inset = self.view.safeAreaInsets;
    CGFloat width = self.view.bounds.size.width;
    CGFloat top = inset.top + 4.0;
    UIButton *close = [self.view viewWithTag:1001];
    close.frame = CGRectMake(12.0, top, 36.0, 36.0);
    UILabel *title = (UILabel *)[self.view viewWithTag:1002];
    title.frame = CGRectMake(60.0, top, width - 120.0, 36.0);
    _clipboardButton.frame = CGRectMake(width - 12.0 - 62.0, top, 62.0, 34.0);
    _textView.frame = CGRectMake(12.0, top + 48.0, width - 24.0, self.view.bounds.size.height - top - 48.0 - inset.bottom - 12.0);
    _spinner.frame = CGRectMake((width - 24.0) / 2.0, CGRectGetMidY(_textView.frame) - 30.0, 24.0, 24.0);
    _hintLabel.frame = CGRectMake(20.0, CGRectGetMidY(_textView.frame) + 6.0, width - 40.0, 20.0);
}

- (void)copyTapped
{
    if (self.probeText.length == 0) return;
    UIPasteboard.generalPasteboard.string = self.probeText;
    [self.clipboardButton setTitle:@"已复制" forState:UIControlStateNormal];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [self.clipboardButton setTitle:@"复制" forState:UIControlStateNormal];
    });
}

- (void)closeTapped
{
    void (^completion)(void) = self.onClose;
    [self dismissViewControllerAnimated:YES completion:completion];
}

@end

#pragma mark - Report controller

@interface WrappedReportViewController : UIViewController
@property (nonatomic, copy) void (^onClose)(void);
@property (nonatomic, assign) NSInteger year;
@property (nonatomic, assign) BOOL anonymous;
@property (nonatomic, assign) BOOL loading;
@property (nonatomic, strong, nullable) WrappedReport *report;
@property (nonatomic, strong, nullable) WrappedCancelToken *token;
@property (nonatomic, strong) UIScrollView *scrollView;
@property (nonatomic, strong) UIStackView *contentStack;
@property (nonatomic, strong) UIButton *closeButton;
@property (nonatomic, strong) UIButton *shareButton;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, weak, nullable) UIProgressView *progressView;
@property (nonatomic, weak, nullable) UILabel *stageLabel;
@property (nonatomic, weak, nullable) UIActivityIndicatorView *spinner;
@end

@implementation WrappedReportViewController

- (void)viewDidLoad
{
    [super viewDidLoad];
    self.view.backgroundColor = WrappedColor(WRAPPED_COLOR_BG);
    self.modalPresentationStyle = UIModalPresentationFullScreen;
    self.modalPresentationCapturesStatusBarAppearance = YES;
    self.year = [NSCalendar.currentCalendar component:NSCalendarUnitYear fromDate:NSDate.date];
    self.anonymous = [NSUserDefaults.standardUserDefaults boolForKey:@"Wrapped.anonymous"];

    _closeButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [_closeButton setTitle:@"✕" forState:UIControlStateNormal];
    _closeButton.titleLabel.font = WrappedFont(17.0, UIFontWeightSemibold);
    [_closeButton setTitleColor:WrappedColor(WRAPPED_COLOR_TEXT) forState:UIControlStateNormal];
    _closeButton.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.08];
    _closeButton.layer.cornerRadius = 18.0;
    [_closeButton addTarget:self action:@selector(closeTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:_closeButton];

    _titleLabel = WrappedLabel(@"微信年鉴", WrappedFont(17.0, UIFontWeightSemibold), WrappedColor(WRAPPED_COLOR_TEXT));
    _titleLabel.textAlignment = NSTextAlignmentCenter;
    [self.view addSubview:_titleLabel];

    _shareButton = WrappedPillButton(@"导出长图", WrappedColor(WRAPPED_COLOR_GREEN), UIColor.whiteColor, 13.0);
    [_shareButton addTarget:self action:@selector(exportTapped) forControlEvents:UIControlEventTouchUpInside];
    _shareButton.enabled = NO;
    _shareButton.alpha = 0.45;
    [self.view addSubview:_shareButton];

    _scrollView = [[UIScrollView alloc] initWithFrame:CGRectZero];
    _scrollView.alwaysBounceVertical = YES;
    _scrollView.showsVerticalScrollIndicator = NO;
    _scrollView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    [self.view addSubview:_scrollView];

    _contentStack = WrappedVStack(14.0);
    [_scrollView addSubview:_contentStack];
    [NSLayoutConstraint activateConstraints:@[
        [_contentStack.leadingAnchor constraintEqualToAnchor:_scrollView.contentLayoutGuide.leadingAnchor constant:16.0],
        [_contentStack.trailingAnchor constraintEqualToAnchor:_scrollView.contentLayoutGuide.trailingAnchor constant:-16.0],
        [_contentStack.topAnchor constraintEqualToAnchor:_scrollView.contentLayoutGuide.topAnchor constant:10.0],
        [_contentStack.bottomAnchor constraintEqualToAnchor:_scrollView.contentLayoutGuide.bottomAnchor constant:-28.0],
        [_contentStack.widthAnchor constraintEqualToAnchor:_scrollView.frameLayoutGuide.widthAnchor constant:-32.0],
    ]];

    [self loadYear];
}

- (UIStatusBarStyle)preferredStatusBarStyle
{
    return UIStatusBarStyleLightContent;
}

- (void)viewDidLayoutSubviews
{
    [super viewDidLayoutSubviews];
    UIEdgeInsets inset = self.view.safeAreaInsets;
    CGFloat width = self.view.bounds.size.width;
    CGFloat top = inset.top + 4.0;
    _closeButton.frame = CGRectMake(12.0, top, 36.0, 36.0);
    _shareButton.frame = CGRectMake(width - 12.0 - 88.0, top + 1.0, 88.0, 34.0);
    _titleLabel.frame = CGRectMake(56.0, top, width - 112.0, 36.0);
    _scrollView.frame = CGRectMake(0.0, top + 46.0, width, self.view.bounds.size.height - top - 46.0);
    UIEdgeInsets indicatorInsets = _scrollView.verticalScrollIndicatorInsets;
    indicatorInsets.bottom = inset.bottom;
    _scrollView.verticalScrollIndicatorInsets = indicatorInsets;
}

- (void)closeTapped
{
    if (self.token) self.token.cancelled = YES;
    if (self.onClose) self.onClose();
    else [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)updateChrome
{
    BOOL canShare = !self.loading && self.report != nil && self.report.hasData;
    self.shareButton.enabled = canShare;
    self.shareButton.alpha = canShare ? 1.0 : 0.45;
}

#pragma mark Loading + caching

- (void)loadYear
{
    if (self.token) {
        self.token.cancelled = YES;
        self.token = nil;
    }
    WrappedReport *cached = [WrappedStats cachedReportForYear:self.year];
    if (cached) {
        self.report = cached;
        self.loading = NO;
        [self renderReportKeepingScroll:NO];
        [self updateChrome];
        return;
    }
    [self startGeneration];
}

- (void)startGeneration
{
    if (self.token) self.token.cancelled = YES;
    WrappedCancelToken *token = [WrappedCancelToken new];
    self.token = token;
    self.loading = YES;
    self.report = nil;
    [self updateChrome];
    [self showLoading];
    NSInteger year = self.year;
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        WrappedReport *report = [WrappedStats generateReportForYear:year progress:^(NSString *stage, double fraction) {
            dispatch_async(dispatch_get_main_queue(), ^{
                WrappedReportViewController *strongSelf = weakSelf;
                if (!strongSelf || strongSelf.token != token) return;
                strongSelf.stageLabel.text = stage;
                strongSelf.progressView.progress = (float)fraction;
            });
        } cancelled:^BOOL{
            return token.cancelled;
        }];
        dispatch_async(dispatch_get_main_queue(), ^{
            WrappedReportViewController *strongSelf = weakSelf;
            if (!strongSelf || strongSelf.token != token) return;
            strongSelf.token = nil;
            strongSelf.loading = NO;
            strongSelf.report = report;
            [WrappedStats saveReport:report];
            [strongSelf renderReportKeepingScroll:NO];
            [strongSelf updateChrome];
        });
    });
}

- (void)showLoading
{
    for (UIView *view in self.contentStack.arrangedSubviews.copy) {
        [self.contentStack removeArrangedSubview:view];
        [view removeFromSuperview];
    }
    UIView *card = [[UIView alloc] initWithFrame:CGRectZero];
    card.backgroundColor = WrappedColor(WRAPPED_COLOR_CARD);
    card.layer.cornerRadius = 22.0;
    card.layer.masksToBounds = YES;
    card.translatesAutoresizingMaskIntoConstraints = NO;

    UIActivityIndicatorView *spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    spinner.color = WrappedColor(WRAPPED_COLOR_GREEN);
    spinner.translatesAutoresizingMaskIntoConstraints = NO;
    [spinner startAnimating];
    UILabel *label = WrappedLabel(@"正在扫描本机聊天数据库…", WrappedFont(15.0, UIFontWeightSemibold), WrappedColor(WRAPPED_COLOR_TEXT));
    label.textAlignment = NSTextAlignmentCenter;
    label.numberOfLines = 0;
    UIProgressView *progress = [[UIProgressView alloc] initWithProgressViewStyle:UIProgressViewStyleDefault];
    progress.progressTintColor = WrappedColor(WRAPPED_COLOR_GREEN);
    progress.trackTintColor = [UIColor colorWithWhite:1.0 alpha:0.09];
    progress.progress = 0.02;
    progress.translatesAutoresizingMaskIntoConstraints = NO;
    [progress.heightAnchor constraintEqualToConstant:5.0].active = YES;
    UILabel *hint = WrappedLabel(@"全程在本机读取与统计，不会上传任何内容", WrappedFont(12.0, UIFontWeightRegular), WrappedColor(WRAPPED_COLOR_SECONDARY));
    hint.textAlignment = NSTextAlignmentCenter;
    hint.numberOfLines = 0;

    UIStackView *stack = WrappedVStack(14.0);
    stack.alignment = UIStackViewAlignmentCenter;
    [stack addArrangedSubview:spinner];
    [stack addArrangedSubview:label];
    [stack addArrangedSubview:progress];
    [stack addArrangedSubview:hint];
    [stack setCustomSpacing:8.0 afterView:spinner];
    [stack setCustomSpacing:10.0 afterView:label];
    [stack.widthAnchor constraintEqualToConstant:270.0].active = YES;
    [card addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.topAnchor constraintEqualToAnchor:card.topAnchor constant:30.0],
        [stack.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-28.0],
        [stack.centerXAnchor constraintEqualToAnchor:card.centerXAnchor],
    ]];
    [self.contentStack addArrangedSubview:card];
    [self.contentStack setCustomSpacing:0.0 afterView:card];
    self.spinner = spinner;
    self.stageLabel = label;
    self.progressView = progress;
}

#pragma mark Build content

- (UIStackView *)yearRow
{
    UIStackView *row = WrappedHStack(8.0, UIStackViewDistributionFill);
    row.alignment = UIStackViewAlignmentCenter;
    NSInteger currentYear = [NSCalendar.currentCalendar component:NSCalendarUnitYear fromDate:NSDate.date];
    UIButton *previous = [UIButton buttonWithType:UIButtonTypeSystem];
    [previous setTitle:@"‹" forState:UIControlStateNormal];
    previous.titleLabel.font = WrappedFont(26.0, UIFontWeightMedium);
    [previous setTitleColor:WrappedColor(WRAPPED_COLOR_GREEN) forState:UIControlStateNormal];
    previous.enabled = !self.loading && self.year > 2011;
    [previous addTarget:self action:@selector(previousYearTapped) forControlEvents:UIControlEventTouchUpInside];
    [previous.widthAnchor constraintEqualToConstant:44.0].active = YES;
    [previous.heightAnchor constraintEqualToConstant:34.0].active = YES;

    UIButton *next = [UIButton buttonWithType:UIButtonTypeSystem];
    [next setTitle:@"›" forState:UIControlStateNormal];
    next.titleLabel.font = WrappedFont(26.0, UIFontWeightMedium);
    [next setTitleColor:WrappedColor(WRAPPED_COLOR_GREEN) forState:UIControlStateNormal];
    next.enabled = !self.loading && self.year < currentYear;
    [next addTarget:self action:@selector(nextYearTapped) forControlEvents:UIControlEventTouchUpInside];
    [next.widthAnchor constraintEqualToConstant:44.0].active = YES;
    [next.heightAnchor constraintEqualToConstant:34.0].active = YES;

    UILabel *label = WrappedLabel([NSString stringWithFormat:@"%ld 年", (long)self.year], WrappedFont(15.0, UIFontWeightSemibold), WrappedColor(WRAPPED_COLOR_SECONDARY));
    label.textAlignment = NSTextAlignmentCenter;
    label.numberOfLines = 1;
    [row addArrangedSubview:previous];
    [row addArrangedSubview:label];
    [row addArrangedSubview:next];
    return row;
}

- (UIView *)messageBlockWithCaption:(NSString *)caption message:(NSDictionary<NSString *, id> *)message
{
    UIStackView *stack = WrappedVStack(6.0);
    UILabel *captionLabel = WrappedLabel(caption, WrappedFont(11.0, UIFontWeightSemibold), WrappedColor(WRAPPED_COLOR_GREEN));
    captionLabel.numberOfLines = 0;
    [stack addArrangedSubview:captionLabel];

    UIView *box = [[UIView alloc] initWithFrame:CGRectZero];
    box.backgroundColor = WrappedColorAlpha(WRAPPED_COLOR_GREEN, 0.09);
    box.layer.cornerRadius = 12.0;
    box.layer.masksToBounds = YES;
    box.translatesAutoresizingMaskIntoConstraints = NO;
    UILabel *preview = WrappedLabel(WrappedSafeString(message[@"preview"]), WrappedFont(14.0, UIFontWeightRegular), WrappedColor(WRAPPED_COLOR_TEXT));
    preview.numberOfLines = 2;
    preview.translatesAutoresizingMaskIntoConstraints = NO;
    [box addSubview:preview];
    [NSLayoutConstraint activateConstraints:@[
        [preview.leadingAnchor constraintEqualToAnchor:box.leadingAnchor constant:14.0],
        [preview.trailingAnchor constraintEqualToAnchor:box.trailingAnchor constant:-14.0],
        [preview.topAnchor constraintEqualToAnchor:box.topAnchor constant:11.0],
        [preview.bottomAnchor constraintEqualToAnchor:box.bottomAnchor constant:-11.0],
    ]];
    [stack addArrangedSubview:box];
    return stack;
}

- (UIView *)emptyCardForReport:(WrappedReport *)report export:(BOOL)export
{
    UIStackView *content = WrappedVStack(12.0);
    UILabel *message = WrappedLabel(@"没有找到这一年的可统计消息", WrappedFont(16.0, UIFontWeightSemibold), WrappedColor(WRAPPED_COLOR_TEXT));
    UILabel *detail = WrappedLabel(@"请确认微信已登录、打开过聊天，并包含所选年份的记录。也可以先用诊断信息查看数据库是否已加密或被跳过。", WrappedFont(13.0, UIFontWeightRegular), WrappedColor(WRAPPED_COLOR_SECONDARY));
    detail.numberOfLines = 0;
    [content addArrangedSubview:message];
    [content addArrangedSubview:detail];
    if (!export) {
        UIStackView *buttons = WrappedHStack(10.0, UIStackViewDistributionFillEqually);
        UIButton *refresh = WrappedPillButton(@"重新统计", WrappedColor(WRAPPED_COLOR_GREEN), UIColor.whiteColor, 13.0);
        [refresh addTarget:self action:@selector(quickRefreshTapped) forControlEvents:UIControlEventTouchUpInside];
        UIButton *diagnostics = WrappedPillButton(@"诊断信息", WrappedColor(WRAPPED_COLOR_CARD_ALT), WrappedColor(WRAPPED_COLOR_GREEN), 13.0);
        [diagnostics addTarget:self action:@selector(diagnosticsTapped) forControlEvents:UIControlEventTouchUpInside];
        [refresh.heightAnchor constraintEqualToConstant:38.0].active = YES;
        [diagnostics.heightAnchor constraintEqualToConstant:38.0].active = YES;
        [buttons addArrangedSubview:refresh];
        [buttons addArrangedSubview:diagnostics];
        [content addArrangedSubview:buttons];
    }
    return WrappedCard(@"这一年有点安静", @"可能只是没有聊天，也可能是数据被微信加密了", content);
}

- (UIView *)footerCardForReport:(WrappedReport *)report export:(BOOL)export anonymous:(BOOL)anonymous
{
    UIStackView *content = WrappedVStack(8.0);
    UILabel *privacy = WrappedLabel(@"所有统计都在本机完成，只读取本机聊天数据库；不联网，也不会上传任何内容。", WrappedFont(13.0, UIFontWeightRegular), WrappedColor(WRAPPED_COLOR_TEXT));
    privacy.numberOfLines = 0;
    [content addArrangedSubview:privacy];

    UILabel *meta = WrappedLabel([NSString stringWithFormat:@"%@ · 耗时 %.1f 秒 · 生成于 %@",
                                   report.probeSummary,
                                   report.scanSeconds,
                                   WrappedDateStringFromTimestamp((int64_t)report.generatedAt, YES)],
                                  WrappedFont(11.0, UIFontWeightRegular), WrappedColor(WRAPPED_COLOR_SECONDARY));
    meta.numberOfLines = 0;
    [content addArrangedSubview:meta];

    if (report.warnings.count > 0) {
        for (NSString *warning in report.warnings) {
            UILabel *line = WrappedLabel([@"· " stringByAppendingString:warning], WrappedFont(11.0, UIFontWeightRegular), WrappedColor(WRAPPED_COLOR_SECONDARY));
            line.numberOfLines = 0;
            [content addArrangedSubview:line];
        }
    } else {
        UILabel *line = WrappedLabel(@"· 统计正常完成，没有发现异常", WrappedFont(11.0, UIFontWeightRegular), WrappedColor(WRAPPED_COLOR_SECONDARY));
        [content addArrangedSubview:line];
    }

    if (!export) {
        [content addArrangedSubview:WrappedSeparator()];
        UIStackView *privateRow = WrappedHStack(8.0, UIStackViewDistributionFill);
        privateRow.alignment = UIStackViewAlignmentCenter;
        UILabel *privateLabel = WrappedLabel(@"隐藏联系人和群名", WrappedFont(14.0, UIFontWeightMedium), WrappedColor(WRAPPED_COLOR_TEXT));
        UISwitch *toggle = [[UISwitch alloc] initWithFrame:CGRectZero];
        toggle.onTintColor = WrappedColor(WRAPPED_COLOR_GREEN);
        toggle.on = anonymous;
        [toggle addTarget:self action:@selector(anonymousSwitchChanged:) forControlEvents:UIControlEventValueChanged];
        [toggle setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
        [privateRow addArrangedSubview:privateLabel];
        [privateRow addArrangedSubview:toggle];
        [content addArrangedSubview:privateRow];

        UIStackView *buttons = WrappedHStack(10.0, UIStackViewDistributionFillEqually);
        UIButton *refresh = WrappedPillButton(@"重新统计", WrappedColor(WRAPPED_COLOR_GREEN), UIColor.whiteColor, 13.0);
        [refresh addTarget:self action:@selector(quickRefreshTapped) forControlEvents:UIControlEventTouchUpInside];
        UIButton *diagnostics = WrappedPillButton(@"诊断信息", WrappedColor(WRAPPED_COLOR_CARD_ALT), WrappedColor(WRAPPED_COLOR_GREEN), 13.0);
        [diagnostics addTarget:self action:@selector(diagnosticsTapped) forControlEvents:UIControlEventTouchUpInside];
        [refresh.heightAnchor constraintEqualToConstant:38.0].active = YES;
        [diagnostics.heightAnchor constraintEqualToConstant:38.0].active = YES;
        [buttons addArrangedSubview:refresh];
        [buttons addArrangedSubview:diagnostics];
        [content addArrangedSubview:buttons];
    }
    return WrappedCard(@"关于这份报告", nil, content);
}

- (NSArray<UIView *> *)reportViewsForReport:(WrappedReport *)report export:(BOOL)export anonymous:(BOOL)anonymous
{
    NSMutableArray<UIView *> *views = [NSMutableArray array];
    WrappedHeroView *hero = [[WrappedHeroView alloc] initWithFrame:CGRectZero];
    [hero configureWithReport:report anonymous:anonymous];
    [views addObject:hero];

    if (report.totalMessages <= 0) {
        [views addObject:[self emptyCardForReport:report export:export]];
        [views addObject:[self footerCardForReport:report export:export anonymous:anonymous]];
        return views.copy;
    }

    int64_t total = report.totalMessages;

    /* Chat rhythm */
    NSInteger maxMonth = WrappedIndexOfMaximum(report.monthly);
    WrappedChartView *monthChart = [[WrappedChartView alloc] initWithFrame:CGRectZero];
    monthChart.barColor = WrappedColor(WRAPPED_COLOR_GREEN);
    [monthChart setValues:report.monthly labels:WrappedMonthLabels()];
    monthChart.highlightedIndex = maxMonth;
    UIStackView *monthContent = WrappedVStack(10.0);
    [monthContent addArrangedSubview:monthChart];
    if (report.mostActiveDay.length > 0) {
        [monthContent addArrangedSubview:WrappedKeyValue(@"最活跃的一天", [NSString stringWithFormat:@"%@ · %@ 条", report.mostActiveDay, WrappedExactCount(report.mostActiveDayCount)])];
    }
    [monthContent addArrangedSubview:WrappedKeyValue(@"最长连续活跃", [NSString stringWithFormat:@"%ld 天", (long)report.longestStreak])];
    [monthContent addArrangedSubview:WrappedKeyValue(@"活跃天数", [NSString stringWithFormat:@"%lld 天", report.activeDays])];
    NSString *monthSubtitle = maxMonth >= 0 ? [NSString stringWithFormat:@"每月消息量 · 最高在 %ld 月", (long)(maxMonth + 1)] : @"每月消息量";
    [views addObject:WrappedCard(@"聊天节奏", monthSubtitle, monthContent)];

    /* 24 hours */
    NSInteger maxHour = WrappedIndexOfMaximum(report.hourly);
    WrappedChartView *hourChart = [[WrappedChartView alloc] initWithFrame:CGRectZero];
    hourChart.barColor = WrappedColor(0x48A8FF);
    [hourChart setValues:report.hourly labels:WrappedHourLabels()];
    hourChart.highlightedIndex = maxHour;
    UIStackView *hourContent = WrappedVStack(10.0);
    [hourContent addArrangedSubview:hourChart];
    double deepRatio = (double)report.deepNightMessages / (double)MAX((int64_t)1, total) * 100.0;
    [hourContent addArrangedSubview:WrappedKeyValue(@"最活跃时段", maxHour >= 0 ? [NSString stringWithFormat:@"%ld 点 · %@ 条", (long)maxHour, WrappedExactCount([report.hourly[maxHour] longLongValue])] : @"—")];
    [hourContent addArrangedSubview:WrappedKeyValue(@"凌晨 0–5 点", [NSString stringWithFormat:@"%@ 条 · %.1f%%", WrappedExactCount(report.deepNightMessages), deepRatio])];
    [views addObject:WrappedCard(@"一天的节奏", @"24 小时消息分布", hourContent)];

    /* Content profile */
    UIStackView *contentProfile = WrappedVStack(14.0);
    [contentProfile addArrangedSubview:WrappedMetricRow(@[
        WrappedMetric(WrappedHumanCount(report.typeText), @"文字", 24.0),
        WrappedMetric(WrappedHumanCount(report.typeImage), @"图片", 24.0),
    ])];
    [contentProfile addArrangedSubview:WrappedMetricRow(@[
        WrappedMetric(WrappedHumanCount(report.typeVoice), @"语音", 24.0),
        WrappedMetric(WrappedHumanCount(report.typeVideo), @"视频", 24.0),
    ])];
    [contentProfile addArrangedSubview:WrappedMetricRow(@[
        WrappedMetric(WrappedHumanCount(report.typeSticker), @"表情包", 24.0),
        WrappedMetric(WrappedHumanCount(report.fileMessageCount), @"文件", 24.0),
    ])];
    [contentProfile addArrangedSubview:WrappedMetricRow(@[
        WrappedMetric(WrappedHumanCount(report.redPacketCount + report.transferCount), @"红包 / 转账", 24.0),
        WrappedMetric(WrappedHumanCount(report.linkCount + report.miniProgramCount), @"链接 / 小程序", 24.0),
    ])];
    [contentProfile addArrangedSubview:WrappedSeparator()];
    double averageText = report.textMessages > 0 ? (double)report.textCharacters / (double)report.textMessages : 0.0;
    [contentProfile addArrangedSubview:WrappedKeyValue(@"文字消息", report.textMessages > 0 ? [NSString stringWithFormat:@"%@ 条 · 共 %@ 字", WrappedExactCount(report.textMessages), WrappedExactCount(report.textCharacters)] : @"—")];
    [contentProfile addArrangedSubview:WrappedKeyValue(@"平均每条文字", report.textMessages > 0 ? [NSString stringWithFormat:@"%.1f 字", averageText] : @"—")];
    [contentProfile addArrangedSubview:WrappedKeyValue(@"最长一条文字", report.longestTextLength > 0 ? [NSString stringWithFormat:@"%@ 字", WrappedExactCount(report.longestTextLength)] : @"—")];
    if (report.typeVoice > 0) {
        [contentProfile addArrangedSubview:WrappedKeyValue(@"最长语音", [NSString stringWithFormat:@"%ld 秒 · 共 %@ 条", (long)report.longestVoiceSeconds, WrappedExactCount(report.typeVoice)])];
    }
    [views addObject:WrappedCard(@"内容画像", @"消息类型与文字产出", contentProfile)];

    /* Words */
    UIStackView *wordsContent = WrappedVStack(8.0);
    if (report.topWords.count > 0) {
        [wordsContent addArrangedSubview:WrappedChipScroller(report.topWords, NO)];
    } else {
        [wordsContent addArrangedSubview:WrappedLabel(@"文字消息太少，暂时没有高频词。", WrappedFont(13.0, UIFontWeightRegular), WrappedColor(WRAPPED_COLOR_SECONDARY))];
    }
    [views addObject:WrappedCard(@"年度高频词", report.wordsCompleted ? @"来自全部文本消息" : @"抽样自前 15 万条文本消息", wordsContent)];

    /* Emoji */
    UIStackView *emojiContent = WrappedVStack(8.0);
    if (report.topEmojis.count > 0) {
        NSInteger rank = 1;
        for (NSDictionary *entry in report.topEmojis) {
            [emojiContent addArrangedSubview:WrappedRankRow(rank,
                                                             WrappedSafeString(entry[@"text"]),
                                                             [NSString stringWithFormat:@"%@ 次", WrappedHumanCount([entry[@"count"] longLongValue])],
                                                             rank <= 3 ? WrappedColor(WRAPPED_COLOR_GOLD) : WrappedColor(WRAPPED_COLOR_SECONDARY))];
            rank++;
        }
    } else {
        [emojiContent addArrangedSubview:WrappedLabel(@"今年没怎么用表情。", WrappedFont(13.0, UIFontWeightRegular), WrappedColor(WRAPPED_COLOR_SECONDARY))];
    }
    [emojiContent addArrangedSubview:WrappedKeyValue(@"表情出现次数", WrappedExactCount(report.emojiOccurrences))];
    [views addObject:WrappedCard(@"常用表情", @"方括号表情与系统表情", emojiContent)];

    /* Contacts */
    UIStackView *contactContent = WrappedVStack(8.0);
    if (report.topContacts.count > 0) {
        NSInteger rank = 1;
        for (NSDictionary *entry in report.topContacts) {
            NSString *name = WrappedDisplayName(WrappedSafeString(entry[@"name"]), rank - 1, NO, anonymous);
            NSString *detail = [NSString stringWithFormat:@"%@ 条 · 发 %@", WrappedHumanCount([entry[@"count"] longLongValue]), WrappedHumanCount([entry[@"sent"] longLongValue])];
            [contactContent addArrangedSubview:WrappedRankRow(rank, name, detail, rank <= 3 ? WrappedColor(WRAPPED_COLOR_GOLD) : WrappedColor(WRAPPED_COLOR_SECONDARY))];
            rank++;
        }
    } else {
        [contactContent addArrangedSubview:WrappedLabel(@"这一年没有单聊数据。", WrappedFont(13.0, UIFontWeightRegular), WrappedColor(WRAPPED_COLOR_SECONDARY))];
    }
    [views addObject:WrappedCard(@"最常聊的人", @"按本年度消息条数", contactContent)];

    /* Groups */
    UIStackView *groupContent = WrappedVStack(8.0);
    if (report.topGroups.count > 0) {
        NSInteger rank = 1;
        for (NSDictionary *entry in report.topGroups) {
            NSString *name = WrappedDisplayName(WrappedSafeString(entry[@"name"]), rank - 1, YES, anonymous);
            NSString *detail = [NSString stringWithFormat:@"%@ 条 · 发 %@", WrappedHumanCount([entry[@"count"] longLongValue]), WrappedHumanCount([entry[@"sent"] longLongValue])];
            [groupContent addArrangedSubview:WrappedRankRow(rank, name, detail, rank <= 3 ? WrappedColor(WRAPPED_COLOR_GOLD) : WrappedColor(WRAPPED_COLOR_SECONDARY))];
            rank++;
        }
    } else {
        [groupContent addArrangedSubview:WrappedLabel(@"这一年没有群聊数据。", WrappedFont(13.0, UIFontWeightRegular), WrappedColor(WRAPPED_COLOR_SECONDARY))];
    }
    [views addObject:WrappedCard(@"最热闹的群", @"按本年度消息条数", groupContent)];

    /* First and last message */
    NSArray<NSDictionary *> *edgeMessages = @[report.firstMessage ?: @{}, report.lastMessage ?: @{}];
    NSArray<NSNumber *> *edgeIsFirst = @[@YES, @NO];
    if (report.firstMessage || report.lastMessage) {
        UIStackView *edgeContent = WrappedVStack(12.0);
        for (NSUInteger i = 0; i < edgeMessages.count; i++) {
            NSDictionary *message = edgeMessages[i];
            if (message.count == 0) continue;
            BOOL first = edgeIsFirst[i].boolValue;
            int64_t timestamp = [message[@"time"] longLongValue];
            BOOL outgoing = [message[@"outgoing"] boolValue];
            BOOL group = [message[@"group"] boolValue];
            NSString *who = nil;
            if (outgoing) {
                who = @"我发出的";
            } else if (anonymous) {
                who = group ? @"来自某个群聊" : @"来自某位好友";
            } else {
                who = [NSString stringWithFormat:@"来自 %@", WrappedSafeString(message[@"chatName"])];
            }
            NSString *caption = [NSString stringWithFormat:@"%@ · %@ · %@", first ? @"第一条" : @"最后一条", WrappedNiceDate(timestamp), who];
            [edgeContent addArrangedSubview:[self messageBlockWithCaption:caption message:message]];
        }
        [views addObject:WrappedCard(@"这一年的开头和结尾", nil, edgeContent)];
    }

    [views addObject:[self footerCardForReport:report export:export anonymous:anonymous]];
    return views.copy;
}

- (void)renderReportKeepingScroll:(BOOL)keepScroll
{
    CGPoint offset = self.scrollView.contentOffset;
    for (UIView *view in self.contentStack.arrangedSubviews.copy) {
        [self.contentStack removeArrangedSubview:view];
        [view removeFromSuperview];
    }
    if (self.loading) return;
    if (self.report == nil) return;
    [self.contentStack addArrangedSubview:[self yearRow]];
    NSArray<UIView *> *views = [self reportViewsForReport:self.report export:NO anonymous:self.anonymous];
    for (UIView *view in views) [self.contentStack addArrangedSubview:view];
    [self.view setNeedsLayout];
    [self.view layoutIfNeeded];
    if (keepScroll) {
        CGSize content = self.scrollView.contentSize;
        CGFloat maxY = MAX(0.0, content.height - self.scrollView.bounds.size.height);
        offset.y = MIN(MAX(0.0, offset.y), maxY);
        self.scrollView.contentOffset = offset;
    } else {
        self.scrollView.contentOffset = CGPointZero;
    }
}

#pragma mark Actions

- (void)previousYearTapped
{
    if (self.loading || self.year <= 2011) return;
    self.year--;
    [self loadYear];
}

- (void)nextYearTapped
{
    if (self.loading) return;
    NSInteger currentYear = [NSCalendar.currentCalendar component:NSCalendarUnitYear fromDate:NSDate.date];
    if (self.year >= currentYear) return;
    self.year++;
    [self loadYear];
}

- (void)quickRefreshTapped
{
    if (self.loading) return;
    [self startGeneration];
}

- (void)anonymousSwitchChanged:(UISwitch *)sender
{
    self.anonymous = sender.isOn;
    [NSUserDefaults.standardUserDefaults setBool:self.anonymous forKey:@"Wrapped.anonymous"];
    [NSUserDefaults.standardUserDefaults synchronize];
    [self renderReportKeepingScroll:YES];
}

- (void)diagnosticsTapped
{
    WrappedDiagnosticsViewController *controller = [WrappedDiagnosticsViewController new];
    [self presentViewController:controller animated:YES completion:nil];
}

- (void)exportTapped
{
    if (self.loading || self.report == nil || !self.report.hasData) return;
    UIStackView *exportStack = WrappedVStack(14.0);
    NSArray<UIView *> *views = [self reportViewsForReport:self.report export:YES anonymous:self.anonymous];
    for (UIView *view in views) [exportStack addArrangedSubview:view];

    CGFloat width = MIN(430.0, MAX(320.0, UIScreen.mainScreen.bounds.size.width));
    UIView *container = [[UIView alloc] initWithFrame:CGRectMake(0.0, 0.0, width, 100.0)];
    container.backgroundColor = WrappedColor(WRAPPED_COLOR_BG);
    [container addSubview:exportStack];
    [NSLayoutConstraint activateConstraints:@[
        [container.widthAnchor constraintEqualToConstant:width],
        [exportStack.topAnchor constraintEqualToAnchor:container.topAnchor constant:24.0],
        [exportStack.leadingAnchor constraintEqualToAnchor:container.leadingAnchor constant:16.0],
        [exportStack.trailingAnchor constraintEqualToAnchor:container.trailingAnchor constant:-16.0],
        [exportStack.bottomAnchor constraintEqualToAnchor:container.bottomAnchor constant:-24.0],
    ]];
    [container setNeedsLayout];
    [container layoutIfNeeded];
    CGSize fitting = [container systemLayoutSizeFittingSize:CGSizeMake(width, UILayoutFittingCompressedSize.height)
                                 withHorizontalFittingPriority:UILayoutPriorityRequired
                                       verticalFittingPriority:UILayoutPriorityFittingSizeLevel];
    CGFloat height = MAX(120.0, ceil(fitting.height));
    container.frame = CGRectMake(0.0, 0.0, width, height);
    [container setNeedsLayout];
    [container layoutIfNeeded];

    UIGraphicsBeginImageContextWithOptions(container.bounds.size, YES, 2.0);
    CGContextRef context = UIGraphicsGetCurrentContext();
    if (context) [container.layer renderInContext:context];
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    if (!image) return;

    UIActivityViewController *activity = [[UIActivityViewController alloc] initWithActivityItems:@[image] applicationActivities:nil];
    activity.popoverPresentationController.sourceView = self.shareButton;
    activity.popoverPresentationController.sourceRect = self.shareButton.bounds;
    activity.popoverPresentationController.permittedArrowDirections = UIPopoverArrowDirectionAny;
    [self presentViewController:activity animated:YES completion:nil];
}

@end

#pragma mark - Root controller

@interface WrappedRootViewController : UIViewController
@property (nonatomic, weak, nullable) UIWindow *overlayWindow;
@property (nonatomic, strong, nullable) WrappedFloatingBall *ball;
@property (nonatomic, weak, nullable) UIWindow *previousKeyWindow;
@property (nonatomic, weak, nullable) WrappedReportViewController *reportVC;
@property (nonatomic, assign) BOOL dragging;
@end

@implementation WrappedRootViewController

- (void)loadView
{
    self.view = [[WrappedPassthroughView alloc] initWithFrame:UIScreen.mainScreen.bounds];
    self.view.backgroundColor = UIColor.clearColor;
}

- (void)viewDidLoad
{
    [super viewDidLoad];
    WrappedFloatingBall *ball = [[WrappedFloatingBall alloc] initWithFrame:CGRectMake(0.0, 0.0, 54.0, 54.0)];
    __weak typeof(self) weakSelf = self;
    ball.onTap = ^{
        [weakSelf openReport];
    };
    ball.onLongPress = ^{
        [weakSelf showBallMenu];
    };
    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handlePan:)];
    pan.maximumNumberOfTouches = 1;
    [ball addGestureRecognizer:pan];
    self.ball = ball;
    [self.view addSubview:ball];
}

- (void)viewDidLayoutSubviews
{
    [super viewDidLayoutSubviews];
    if (!self.dragging) [self positionBall];
}

- (void)positionBall
{
    if (!self.ball || self.view.bounds.size.width <= 0.0) return;
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    double ratioX = [defaults objectForKey:@"Wrapped.ball.x"] ? [defaults doubleForKey:@"Wrapped.ball.x"] : 0.90;
    double ratioY = [defaults objectForKey:@"Wrapped.ball.y"] ? [defaults doubleForKey:@"Wrapped.ball.y"] : 0.62;
    UIEdgeInsets inset = self.view.safeAreaInsets;
    CGFloat width = self.view.bounds.size.width;
    CGFloat height = self.view.bounds.size.height;
    CGFloat radius = 27.0, margin = 8.0;
    CGFloat minX = radius + margin;
    CGFloat maxX = MAX(minX, width - radius - margin);
    CGFloat minY = inset.top + radius + margin;
    CGFloat maxY = MAX(minY, height - inset.bottom - radius - margin);
    CGFloat x = MIN(MAX(minX, width * ratioX), maxX);
    CGFloat y = MIN(MAX(minY, height * ratioY), maxY);
    self.ball.center = CGPointMake(x, y);
}

- (void)clampBallCenter:(CGPoint)center
{
    CGFloat radius = 27.0, margin = 8.0;
    UIEdgeInsets inset = self.view.safeAreaInsets;
    CGFloat width = self.view.bounds.size.width;
    CGFloat height = self.view.bounds.size.height;
    CGFloat minX = radius + margin, maxX = MAX(minX, width - radius - margin);
    CGFloat minY = inset.top + radius + margin, maxY = MAX(minY, height - inset.bottom - radius - margin);
    center.x = MIN(MAX(minX, center.x), maxX);
    center.y = MIN(MAX(minY, center.y), maxY);
    self.ball.center = center;
}

- (void)handlePan:(UIPanGestureRecognizer *)gesture
{
    if (!self.ball) return;
    if (gesture.state == UIGestureRecognizerStateBegan) {
        self.dragging = YES;
        self.ball.alpha = 0.82;
    }
    CGPoint translation = [gesture translationInView:self.view];
    [gesture setTranslation:CGPointZero inView:self.view];
    CGPoint center = CGPointMake(self.ball.center.x + translation.x, self.ball.center.y + translation.y);
    [self clampBallCenter:center];
    if (gesture.state == UIGestureRecognizerStateEnded || gesture.state == UIGestureRecognizerStateCancelled) {
        self.dragging = NO;
        self.ball.alpha = 1.0;
        UIEdgeInsets inset = self.view.safeAreaInsets;
        CGFloat width = self.view.bounds.size.width;
        CGFloat height = self.view.bounds.size.height;
        CGFloat targetX = (self.ball.center.x < width / 2.0) ? 27.0 + 8.0 : width - 27.0 - 8.0;
        CGPoint target = CGPointMake(targetX, self.ball.center.y);
        [UIView animateWithDuration:0.18 animations:^{
            [self clampBallCenter:target];
        } completion:^(BOOL finished) {
            NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
            [defaults setDouble:self.ball.center.x / MAX(width, 1.0) forKey:@"Wrapped.ball.x"];
            [defaults setDouble:self.ball.center.y / MAX(height - inset.top - inset.bottom, 1.0) forKey:@"Wrapped.ball.y"];
            [defaults synchronize];
        }];
    }
}

- (UIWindow *)currentKeyWindow
{
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *window in ((UIWindowScene *)scene).windows) {
            if (window.isKeyWindow) return window;
        }
    }
    return nil;
}

- (UIWindow *)fallbackWeChatWindow
{
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *window in ((UIWindowScene *)scene).windows) {
            if (window != self.overlayWindow && !window.hidden && window.windowLevel <= UIWindowLevelNormal + 10.0) return window;
        }
    }
    return nil;
}

- (void)restorePreviousKeyWindow
{
    UIWindow *target = self.previousKeyWindow ?: [self fallbackWeChatWindow];
    self.previousKeyWindow = nil;
    if (target && !target.isHidden) [target makeKeyWindow];
    if (@available(iOS 13.0, *)) {
        [self setNeedsStatusBarAppearanceUpdate];
    }
}

- (void)presentFullScreen:(UIViewController *)controller
{
    if (self.presentedViewController) return;
    UIWindow *keyWindow = [self currentKeyWindow];
    if (keyWindow != self.overlayWindow) self.previousKeyWindow = keyWindow;
    [self.overlayWindow makeKeyWindow];
    controller.modalPresentationStyle = UIModalPresentationFullScreen;
    controller.modalTransitionStyle = UIModalTransitionStyleCrossDissolve;
    [self presentViewController:controller animated:YES completion:nil];
}

- (void)openReport
{
    if (self.presentedViewController) return;
    WrappedReportViewController *controller = [WrappedReportViewController new];
    __weak typeof(self) weakSelf = self;
    controller.onClose = ^{
        WrappedRootViewController *strongSelf = weakSelf;
        if (!strongSelf) return;
        [strongSelf dismissViewControllerAnimated:YES completion:^{
            strongSelf.reportVC = nil;
            [strongSelf restorePreviousKeyWindow];
        }];
    };
    self.reportVC = controller;
    [self presentFullScreen:controller];
}

- (void)openDiagnostics
{
    if (self.presentedViewController) return;
    WrappedDiagnosticsViewController *controller = [WrappedDiagnosticsViewController new];
    __weak typeof(self) weakSelf = self;
    controller.onClose = ^{
        [weakSelf restorePreviousKeyWindow];
    };
    [self presentFullScreen:controller];
}

- (void)showBallMenu
{
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"微信年鉴" message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    [sheet addAction:[UIAlertAction actionWithTitle:@"打开微信年鉴" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.12 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [weakSelf openReport];
        });
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"诊断信息" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.12 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [weakSelf openDiagnostics];
        });
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"重置悬浮球位置" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
        NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
        [defaults removeObjectForKey:@"Wrapped.ball.x"];
        [defaults removeObjectForKey:@"Wrapped.ball.y"];
        [defaults synchronize];
        [weakSelf positionBall];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    sheet.popoverPresentationController.sourceView = self.ball;
    sheet.popoverPresentationController.sourceRect = self.ball.bounds;
    sheet.popoverPresentationController.permittedArrowDirections = UIPopoverArrowDirectionAny;
    [self presentViewController:sheet animated:YES completion:nil];
}

@end

#pragma mark - Window manager

@interface WrappedUI ()
@property (nonatomic, strong, nullable) UIWindow *overlayWindow;
@property (nonatomic, strong, nullable) WrappedRootViewController *rootController;
@property (nonatomic, assign) NSInteger startAttempts;
@end

@implementation WrappedUI

+ (instancetype)shared
{
    static WrappedUI *shared;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        shared = [[WrappedUI alloc] init];
    });
    return shared;
}

- (void)start
{
    if (self.overlayWindow) return;
    UIWindowScene *scene = nil;
    UIWindowScene *anyScene = nil;
    for (UIScene *candidate in UIApplication.sharedApplication.connectedScenes) {
        if (![candidate isKindOfClass:UIWindowScene.class]) continue;
        UIWindowScene *windowScene = (UIWindowScene *)candidate;
        if (!anyScene) anyScene = windowScene;
        if (windowScene.activationState == UISceneActivationStateForegroundActive && windowScene.windows.count > 0) {
            scene = windowScene;
            break;
        }
    }
    if (!scene) scene = anyScene;
    if (!scene || scene.windows.count == 0) {
        self.startAttempts++;
        if (self.startAttempts < 120) {
            __weak typeof(self) weakSelf = self;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                [weakSelf start];
            });
        }
        return;
    }
    UIWindow *window = [[UIWindow alloc] initWithWindowScene:scene];
    window.frame = scene.coordinateSpace.bounds;
    window.windowLevel = UIWindowLevelNormal + 500.0;
    window.backgroundColor = UIColor.clearColor;
    window.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    WrappedRootViewController *root = [WrappedRootViewController new];
    root.overlayWindow = window;
    window.rootViewController = root;
    window.hidden = NO;
    self.overlayWindow = window;
    self.rootController = root;
}

@end
