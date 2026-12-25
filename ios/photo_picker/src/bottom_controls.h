#import <UIKit/UIKit.h>

// The lobby's native tab bar, positioned in the game's reserved safe-area layout.
@interface BBBottomRow : UIView
@property(nonatomic) NSInteger pending;
- (instancetype)initWithFrame:(CGRect)frame items:(NSArray<NSDictionary *> *)items;
// Takes new badges and states without dropping a touch. NO when the buttons
// themselves changed and the row must be built again.
- (BOOL)updateFrame:(CGRect)frame items:(NSArray<NSDictionary *> *)items;
// Hidden under a sheet, the row is kept: building a tab bar takes long enough
// to leave a gap when the sheet goes.
@property(nonatomic, readonly) BOOL away;
- (void)fadeIn;
- (void)fadeOut;
@end

void BBSelectionTick(void);
// The game's own Vibration switch, for the ticks the bar gives by itself.
void BBSetHaptics(BOOL on);
