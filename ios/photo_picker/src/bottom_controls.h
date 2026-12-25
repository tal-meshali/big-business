#import <UIKit/UIKit.h>

// A single native row, positioned in the game's reserved safe-area layout.
@interface BBBottomRow : UIView
@property(nonatomic) NSInteger pending;
- (instancetype)initWithFrame:(CGRect)frame dock:(BOOL)dock items:(NSArray<NSDictionary *> *)items;
@end
