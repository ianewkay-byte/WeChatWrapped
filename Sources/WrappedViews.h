#import <UIKit/UIKit.h>
#import "Wrapped.h"

NS_ASSUME_NONNULL_BEGIN

#define WRAPPED_COLOR_BG 0x0A0E10
#define WRAPPED_COLOR_CARD 0x14191D
#define WRAPPED_COLOR_CARD_ALT 0x1A2126
#define WRAPPED_COLOR_TEXT 0xF2F5F3
#define WRAPPED_COLOR_SECONDARY 0x8D9A95
#define WRAPPED_COLOR_GREEN 0x07C160
#define WRAPPED_COLOR_GOLD 0xF6C453

FOUNDATION_EXPORT UIColor *WrappedColor(uint32_t rgb);
FOUNDATION_EXPORT UIColor *WrappedColorAlpha(uint32_t rgb, CGFloat alpha);
FOUNDATION_EXPORT UIFont *WrappedFont(CGFloat size, UIFontWeight weight);
FOUNDATION_EXPORT UIFont *WrappedMonoFont(CGFloat size, UIFontWeight weight);
FOUNDATION_EXPORT UILabel *WrappedLabel(NSString * _Nullable text, UIFont *font, UIColor *color);
FOUNDATION_EXPORT UIStackView *WrappedVStack(CGFloat spacing);
FOUNDATION_EXPORT UIStackView *WrappedHStack(CGFloat spacing, UIStackViewDistribution distribution);
FOUNDATION_EXPORT UIView *WrappedCard(NSString *title, NSString * _Nullable subtitle, UIView *content);
FOUNDATION_EXPORT UIStackView *WrappedMetric(NSString *value, NSString *caption, CGFloat valueSize);
FOUNDATION_EXPORT UIStackView *WrappedMetricRow(NSArray<UIStackView *> *metrics);
FOUNDATION_EXPORT UIView *WrappedKeyValue(NSString *key, NSString *value);
FOUNDATION_EXPORT UIView *WrappedRankRow(NSInteger rank, NSString *title, NSString *value, UIColor *rankColor);
FOUNDATION_EXPORT UIView *WrappedSeparator(void);
FOUNDATION_EXPORT UIScrollView *WrappedChipScroller(NSArray<NSDictionary<NSString *, id> *> *entries, BOOL emoji);
FOUNDATION_EXPORT NSString *WrappedDisplayName(NSString *name, NSInteger index, BOOL isGroup, BOOL anonymous);

@interface WrappedChartView : UIView
@property (nonatomic, copy, nullable) NSArray<NSNumber *> *values;
@property (nonatomic, copy, nullable) NSArray<NSString *> *labels;
@property (nonatomic, assign) NSInteger highlightedIndex;
@property (nonatomic, strong) UIColor *barColor;
- (void)setValues:(NSArray<NSNumber *> *)values labels:(NSArray<NSString *> *)labels;
@end

@interface WrappedHeroView : UIView
- (void)configureWithReport:(WrappedReport *)report anonymous:(BOOL)anonymous;
@end

NS_ASSUME_NONNULL_END
