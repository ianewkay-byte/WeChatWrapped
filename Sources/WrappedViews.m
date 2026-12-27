#import "WrappedViews.h"
#import <QuartzCore/QuartzCore.h>

UIColor *WrappedColor(uint32_t rgb)
{
    return [UIColor colorWithRed:((rgb >> 16) & 0xFF) / 255.0
                           green:((rgb >> 8) & 0xFF) / 255.0
                            blue:(rgb & 0xFF) / 255.0
                           alpha:1.0];
}

UIColor *WrappedColorAlpha(uint32_t rgb, CGFloat alpha)
{
    return [UIColor colorWithRed:((rgb >> 16) & 0xFF) / 255.0
                           green:((rgb >> 8) & 0xFF) / 255.0
                            blue:(rgb & 0xFF) / 255.0
                           alpha:alpha];
}

UIFont *WrappedFont(CGFloat size, UIFontWeight weight)
{
    return [UIFont systemFontOfSize:size weight:weight];
}

UIFont *WrappedMonoFont(CGFloat size, UIFontWeight weight)
{
    return [UIFont monospacedDigitSystemFontOfSize:size weight:weight];
}

UILabel *WrappedLabel(NSString * _Nullable text, UIFont *font, UIColor *color)
{
    UILabel *label = [[UILabel alloc] initWithFrame:CGRectZero];
    label.text = text ?: @"";
    label.font = font;
    label.textColor = color;
    label.numberOfLines = 0;
    label.lineBreakMode = NSLineBreakByWordWrapping;
    return label;
}

UIStackView *WrappedVStack(CGFloat spacing)
{
    UIStackView *stack = [[UIStackView alloc] initWithFrame:CGRectZero];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = spacing;
    stack.alignment = UIStackViewAlignmentFill;
    stack.distribution = UIStackViewDistributionFill;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    return stack;
}

UIStackView *WrappedHStack(CGFloat spacing, UIStackViewDistribution distribution)
{
    UIStackView *stack = [[UIStackView alloc] initWithFrame:CGRectZero];
    stack.axis = UILayoutConstraintAxisHorizontal;
    stack.spacing = spacing;
    stack.alignment = UIStackViewAlignmentFill;
    stack.distribution = distribution;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    return stack;
}

UIView *WrappedCard(NSString *title, NSString * _Nullable subtitle, UIView *content)
{
    UIView *card = [[UIView alloc] initWithFrame:CGRectZero];
    card.backgroundColor = WrappedColor(WRAPPED_COLOR_CARD);
    card.layer.cornerRadius = 22.0;
    card.layer.masksToBounds = YES;
    card.layer.borderWidth = 1.0;
    card.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.045].CGColor;
    card.translatesAutoresizingMaskIntoConstraints = NO;

    UIStackView *stack = WrappedVStack(4.0);
    UIView *lastHeader = nil;
    if (title.length > 0) {
        UILabel *titleLabel = WrappedLabel(title, WrappedFont(17.0, UIFontWeightSemibold), WrappedColor(WRAPPED_COLOR_TEXT));
        [stack addArrangedSubview:titleLabel];
        lastHeader = titleLabel;
    }
    if (subtitle.length > 0) {
        UILabel *subtitleLabel = WrappedLabel(subtitle, WrappedFont(12.0, UIFontWeightRegular), WrappedColor(WRAPPED_COLOR_SECONDARY));
        [stack addArrangedSubview:subtitleLabel];
        lastHeader = subtitleLabel;
    }
    if (lastHeader) [stack setCustomSpacing:12.0 afterView:lastHeader];
    [stack addArrangedSubview:content];
    [card addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.topAnchor constraintEqualToAnchor:card.topAnchor constant:18.0],
        [stack.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:18.0],
        [stack.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-18.0],
        [stack.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-20.0],
    ]];
    return card;
}

UIStackView *WrappedMetric(NSString *value, NSString *caption, CGFloat valueSize)
{
    UIStackView *stack = WrappedVStack(2.0);
    stack.alignment = UIStackViewAlignmentLeading;
    UILabel *valueLabel = WrappedLabel(value, WrappedMonoFont(valueSize, UIFontWeightBold), WrappedColor(WRAPPED_COLOR_TEXT));
    valueLabel.numberOfLines = 1;
    valueLabel.adjustsFontSizeToFitWidth = YES;
    valueLabel.minimumScaleFactor = 0.55;
    UILabel *captionLabel = WrappedLabel(caption, WrappedFont(11.0, UIFontWeightRegular), WrappedColor(WRAPPED_COLOR_SECONDARY));
    captionLabel.numberOfLines = 2;
    [stack addArrangedSubview:valueLabel];
    [stack addArrangedSubview:captionLabel];
    return stack;
}

UIStackView *WrappedMetricRow(NSArray<UIStackView *> *metrics)
{
    UIStackView *row = WrappedHStack(12.0, UIStackViewDistributionFillEqually);
    row.alignment = UIStackViewAlignmentTop;
    for (UIView *view in metrics) [row addArrangedSubview:view];
    return row;
}

UIView *WrappedKeyValue(NSString *key, NSString *value)
{
    UIStackView *row = WrappedHStack(8.0, UIStackViewDistributionFill);
    row.alignment = UIStackViewAlignmentTop;
    UILabel *keyLabel = WrappedLabel(key, WrappedFont(13.0, UIFontWeightRegular), WrappedColor(WRAPPED_COLOR_SECONDARY));
    keyLabel.numberOfLines = 1;
    [keyLabel setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [keyLabel setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    UILabel *valueLabel = WrappedLabel(value, WrappedFont(13.0, UIFontWeightMedium), WrappedColor(WRAPPED_COLOR_TEXT));
    valueLabel.textAlignment = NSTextAlignmentRight;
    [row addArrangedSubview:keyLabel];
    [row addArrangedSubview:valueLabel];
    return row;
}

UIView *WrappedRankRow(NSInteger rank, NSString *title, NSString *value, UIColor *rankColor)
{
    UIStackView *row = WrappedHStack(10.0, UIStackViewDistributionFill);
    row.alignment = UIStackViewAlignmentCenter;
    UILabel *rankLabel = WrappedLabel([NSString stringWithFormat:@"%ld", (long)rank], WrappedMonoFont(13.0, UIFontWeightBold), rankColor);
    rankLabel.textAlignment = NSTextAlignmentCenter;
    rankLabel.numberOfLines = 1;
    [rankLabel.widthAnchor constraintEqualToConstant:22.0].active = YES;
    [rankLabel.heightAnchor constraintEqualToConstant:24.0].active = YES;
    UILabel *titleLabel = WrappedLabel(title, WrappedFont(14.0, UIFontWeightMedium), WrappedColor(WRAPPED_COLOR_TEXT));
    titleLabel.numberOfLines = 1;
    titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    [titleLabel setContentHuggingPriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    [titleLabel setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    UILabel *valueLabel = WrappedLabel(value, WrappedMonoFont(13.0, UIFontWeightRegular), WrappedColor(WRAPPED_COLOR_SECONDARY));
    valueLabel.numberOfLines = 1;
    valueLabel.textAlignment = NSTextAlignmentRight;
    [valueLabel setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [valueLabel setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [row addArrangedSubview:rankLabel];
    [row addArrangedSubview:titleLabel];
    [row addArrangedSubview:valueLabel];
    return row;
}

UIView *WrappedSeparator(void)
{
    UIView *view = [[UIView alloc] initWithFrame:CGRectZero];
    view.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.06];
    view.translatesAutoresizingMaskIntoConstraints = NO;
    [view.heightAnchor constraintEqualToConstant:0.5].active = YES;
    return view;
}

UIScrollView *WrappedChipScroller(NSArray<NSDictionary<NSString *, id> *> *entries, BOOL emoji)
{
    UIScrollView *scroll = [[UIScrollView alloc] initWithFrame:CGRectZero];
    scroll.showsHorizontalScrollIndicator = NO;
    scroll.showsVerticalScrollIndicator = NO;
    scroll.alwaysBounceHorizontal = YES;
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    [scroll.heightAnchor constraintEqualToConstant:38.0].active = YES;

    UIStackView *stack = WrappedHStack(8.0, UIStackViewDistributionFill);
    stack.alignment = UIStackViewAlignmentCenter;
    [scroll addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.leadingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.leadingAnchor],
        [stack.trailingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.trailingAnchor],
        [stack.topAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.topAnchor],
        [stack.bottomAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.bottomAnchor],
        [stack.heightAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.heightAnchor],
    ]];
    for (NSDictionary *entry in entries) {
        NSString *text = WrappedSafeString(entry[@"text"]);
        NSNumber *count = [entry[@"count"] isKindOfClass:NSNumber.class] ? entry[@"count"] : @0;
        NSString *caption = [NSString stringWithFormat:@"%@  %@", text, WrappedHumanCount(count.longLongValue)];
        UIView *chip = [[UIView alloc] initWithFrame:CGRectZero];
        chip.translatesAutoresizingMaskIntoConstraints = NO;
        chip.backgroundColor = emoji ? WrappedColorAlpha(WRAPPED_COLOR_GREEN, 0.18) : [UIColor colorWithWhite:1.0 alpha:0.065];
        chip.layer.cornerRadius = 17.0;
        chip.layer.masksToBounds = YES;
        UILabel *label = WrappedLabel(caption, WrappedFont(13.0, UIFontWeightSemibold), WrappedColor(WRAPPED_COLOR_TEXT));
        label.numberOfLines = 1;
        label.translatesAutoresizingMaskIntoConstraints = NO;
        [chip addSubview:label];
        [NSLayoutConstraint activateConstraints:@[
            [label.leadingAnchor constraintEqualToAnchor:chip.leadingAnchor constant:12.0],
            [label.trailingAnchor constraintEqualToAnchor:chip.trailingAnchor constant:-12.0],
            [label.topAnchor constraintEqualToAnchor:chip.topAnchor constant:7.0],
            [label.bottomAnchor constraintEqualToAnchor:chip.bottomAnchor constant:-7.0],
            [chip.heightAnchor constraintEqualToConstant:34.0],
        ]];
        [stack addArrangedSubview:chip];
    }
    return scroll;
}

NSString *WrappedDisplayName(NSString *name, NSInteger index, BOOL isGroup, BOOL anonymous)
{
    if (!anonymous) return name;
    static NSString *letters = @"ABCDEFGHIJKLMNOPQRSTUVWXYZ";
    NSString *letter = index >= 0 && index < (NSInteger)letters.length ? [letters substringWithRange:NSMakeRange((NSUInteger)index, 1)] : [NSString stringWithFormat:@"%ld", (long)(index + 1)];
    return [NSString stringWithFormat:@"%@ %@", isGroup ? @"群聊" : @"好友", letter];
}

#pragma mark - Chart

@implementation WrappedChartView
@synthesize values = _values;
@synthesize labels = _labels;
@synthesize highlightedIndex = _highlightedIndex;
@synthesize barColor = _barColor;

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self) [self commonInit];
    return self;
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    self = [super initWithCoder:coder];
    if (self) [self commonInit];
    return self;
}

- (void)commonInit
{
    self.backgroundColor = [UIColor clearColor];
    self.opaque = NO;
    self.contentMode = UIViewContentModeRedraw;
    self.barColor = WrappedColor(WRAPPED_COLOR_GREEN);
    _highlightedIndex = -1;
}

- (void)setValues:(NSArray<NSNumber *> *)values labels:(NSArray<NSString *> *)labels
{
    _values = values.copy;
    _labels = labels.copy;
    [self invalidateIntrinsicContentSize];
    [self setNeedsDisplay];
}

- (void)setValues:(NSArray<NSNumber *> *)values
{
    _values = values.copy;
    [self setNeedsDisplay];
}

- (void)setLabels:(NSArray<NSString *> *)labels
{
    _labels = labels.copy;
    [self setNeedsDisplay];
}

- (void)setHighlightedIndex:(NSInteger)highlightedIndex
{
    _highlightedIndex = highlightedIndex;
    [self setNeedsDisplay];
}

- (NSInteger)highlightedIndex
{
    return _highlightedIndex;
}

- (void)setBarColor:(UIColor *)barColor
{
    _barColor = barColor;
    [self setNeedsDisplay];
}

- (CGSize)intrinsicContentSize
{
    return CGSizeMake(UIViewNoIntrinsicMetric, 148.0);
}

- (void)drawRect:(CGRect)rect
{
    [super drawRect:rect];
    if (_values.count == 0 || rect.size.width <= 2.0) return;
    const NSUInteger count = _values.count;
    CGFloat width = rect.size.width;
    CGFloat height = rect.size.height;
    CGFloat labelHeight = 15.0;
    CGFloat topPad = 8.0;
    CGFloat chartHeight = MAX(20.0, height - labelHeight - topPad - 3.0);
    double maximum = 0.0;
    for (NSNumber *number in _values) {
        double value = number.doubleValue;
        if (value > maximum) maximum = value;
    }
    if (maximum <= 0.0) return;

    CGFloat gap = count > 16 ? 2.0 : (count > 8 ? 4.0 : 6.0);
    CGFloat barWidth = (width - gap * (CGFloat)(count - 1)) / (CGFloat)count;
    if (barWidth < 1.0) barWidth = 1.0;

    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSetStrokeColorWithColor(context, [UIColor colorWithWhite:1.0 alpha:0.07].CGColor);
    CGContextSetLineWidth(context, 0.5);
    CGContextMoveToPoint(context, 0.0, topPad + chartHeight + 0.5);
    CGContextAddLineToPoint(context, width, topPad + chartHeight + 0.5);
    CGContextStrokePath(context);

    NSDictionary *labelAttributes = @{
        NSFontAttributeName: [UIFont systemFontOfSize:8.5 weight:UIFontWeightRegular],
        NSForegroundColorAttributeName: WrappedColor(WRAPPED_COLOR_SECONDARY)
    };
    for (NSUInteger i = 0; i < count; i++) {
        double value = _values[i].doubleValue;
        CGFloat barHeight = value <= 0.0 ? 0.0 : (CGFloat)(chartHeight * value / maximum);
        if (value > 0.0 && barHeight < 2.0) barHeight = 2.0;
        CGFloat x = (CGFloat)i * (barWidth + gap);
        CGRect barRect = CGRectMake(x, topPad + chartHeight - barHeight, barWidth, barHeight);
        BOOL highlighted = ((NSInteger)i == _highlightedIndex);
        UIColor *color = highlighted ? self.barColor : [self.barColor colorWithAlphaComponent:0.42];
        if (highlighted && maximum > 0) {
            UIColor *glow = [self.barColor colorWithAlphaComponent:0.20];
            UIBezierPath *glowPath = [UIBezierPath bezierPathWithRoundedRect:CGRectInset(barRect, -2.0, 0.0) cornerRadius:MIN(barWidth / 2.0, 5.0)];
            [glow setFill];
            [glowPath fill];
        }
        UIBezierPath *path = [UIBezierPath bezierPathWithRoundedRect:barRect cornerRadius:MIN(barWidth / 2.0, 4.0)];
        [color setFill];
        [path fill];

        if (i < _labels.count) {
            NSString *label = _labels[i];
            if (label.length == 0) continue;
            CGSize size = [label sizeWithAttributes:labelAttributes];
            CGRect labelRect = CGRectMake(x + (barWidth - size.width) / 2.0,
                                          height - labelHeight - 1.0,
                                          MAX(size.width, barWidth),
                                          labelHeight);
            [label drawInRect:labelRect withAttributes:labelAttributes];
        }
    }
}

@end

#pragma mark - Hero

@interface WrappedHeroView ()
@property (nonatomic, strong) CAGradientLayer *gradientLayer;
@property (nonatomic, strong) UILabel *overlineLabel;
@property (nonatomic, strong) UILabel *yearLabel;
@property (nonatomic, strong) UILabel *numberLabel;
@property (nonatomic, strong) UILabel *captionLabel;
@property (nonatomic, strong) UILabel *splitLabel;
@property (nonatomic, strong) UILabel *tagsLabel;
@end

@implementation WrappedHeroView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self) [self build];
    return self;
}

- (instancetype)initWithCoder:(NSCoder *)coder
{
    self = [super initWithCoder:coder];
    if (self) [self build];
    return self;
}

- (void)build
{
    self.backgroundColor = WrappedColor(0x10241D);
    self.layer.cornerRadius = 26.0;
    self.layer.masksToBounds = YES;
    self.translatesAutoresizingMaskIntoConstraints = NO;

    _gradientLayer = [CAGradientLayer layer];
    _gradientLayer.colors = @[
        (id)WrappedColor(0x153A2C).CGColor,
        (id)WrappedColor(0x10241D).CGColor,
        (id)WrappedColor(0x0D1513).CGColor
    ];
    _gradientLayer.locations = @[@0.0, @0.58, @1.0];
    _gradientLayer.startPoint = CGPointMake(0.0, 0.0);
    _gradientLayer.endPoint = CGPointMake(1.0, 1.0);
    [self.layer insertSublayer:_gradientLayer atIndex:0];

    _overlineLabel = WrappedLabel(@"WECHAT WRAPPED", WrappedFont(11.0, UIFontWeightBold), WrappedColor(WRAPPED_COLOR_GREEN));
    _overlineLabel.numberOfLines = 1;
    _yearLabel = WrappedLabel(@"", WrappedMonoFont(12.0, UIFontWeightSemibold), WrappedColor(WRAPPED_COLOR_SECONDARY));
    _yearLabel.textAlignment = NSTextAlignmentRight;
    _yearLabel.numberOfLines = 1;
    UIStackView *topRow = WrappedHStack(8.0, UIStackViewDistributionFill);
    [_overlineLabel setContentHuggingPriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    [topRow addArrangedSubview:_overlineLabel];
    [topRow addArrangedSubview:_yearLabel];

    _numberLabel = WrappedLabel(@"0", WrappedMonoFont(54.0, UIFontWeightHeavy), WrappedColor(WRAPPED_COLOR_TEXT));
    _numberLabel.numberOfLines = 1;
    _numberLabel.adjustsFontSizeToFitWidth = YES;
    _numberLabel.minimumScaleFactor = 0.55;
    _captionLabel = WrappedLabel(@"", WrappedFont(14.0, UIFontWeightMedium), [UIColor colorWithWhite:1.0 alpha:0.68]);
    _splitLabel = WrappedLabel(@"", WrappedFont(14.0, UIFontWeightRegular), [UIColor colorWithWhite:1.0 alpha:0.80]);
    _tagsLabel = WrappedLabel(@"", WrappedFont(14.0, UIFontWeightSemibold), WrappedColor(WRAPPED_COLOR_GREEN));
    _tagsLabel.numberOfLines = 2;

    UIStackView *stack = WrappedVStack(6.0);
    [stack addArrangedSubview:topRow];
    [stack setCustomSpacing:14.0 afterView:topRow];
    [stack addArrangedSubview:_numberLabel];
    [stack setCustomSpacing:3.0 afterView:_numberLabel];
    [stack addArrangedSubview:_captionLabel];
    [stack setCustomSpacing:12.0 afterView:_captionLabel];
    [stack addArrangedSubview:_splitLabel];
    [stack setCustomSpacing:12.0 afterView:_splitLabel];
    [stack addArrangedSubview:_tagsLabel];
    [self addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.topAnchor constraintEqualToAnchor:self.topAnchor constant:22.0],
        [stack.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:22.0],
        [stack.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-22.0],
        [stack.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-22.0],
    ]];
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    self.gradientLayer.frame = self.bounds;
}

- (void)configureWithReport:(WrappedReport *)report anonymous:(BOOL)anonymous
{
    self.yearLabel.text = [NSString stringWithFormat:@"%ld 年度", (long)report.year];
    NSString *number = WrappedHumanCount(report.totalMessages);
    NSMutableAttributedString *attributed = [[NSMutableAttributedString alloc] initWithString:number
                                                                                 attributes:@{
        NSFontAttributeName: WrappedMonoFont(54.0, UIFontWeightHeavy),
        NSForegroundColorAttributeName: WrappedColor(WRAPPED_COLOR_TEXT)
    }];
    [attributed appendAttributedString:[[NSAttributedString alloc] initWithString:@" 条消息"
                                                                      attributes:@{
        NSFontAttributeName: WrappedFont(17.0, UIFontWeightSemibold),
        NSForegroundColorAttributeName: WrappedColor(WRAPPED_COLOR_GREEN)
    }]];
    self.numberLabel.attributedText = attributed;
    if (report.totalMessages > 0) {
        self.captionLabel.text = [NSString stringWithFormat:@"写在 %ld 年的聊天记录里", (long)report.year];
    } else {
        self.captionLabel.text = @"这一年，微信里静悄悄的";
    }
    self.splitLabel.text = [NSString stringWithFormat:@"发出 %@   ·   收到 %@", WrappedHumanCount(report.sentMessages), WrappedHumanCount(report.receivedMessages)];
    NSArray<NSString *> *tags = report.personalityTags;
    if (tags.count == 0) tags = @[@"微信常驻居民"];
    NSMutableArray<NSString *> *hashtags = [NSMutableArray array];
    for (NSString *tag in tags) [hashtags addObject:[@"#" stringByAppendingString:tag]];
    self.tagsLabel.text = [hashtags componentsJoinedByString:@"  "];
}

@end
