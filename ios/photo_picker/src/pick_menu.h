#import <UIKit/UIKit.h>

// Apple's own pop-up menu, opened from a key the game drew itself. One at a
// time. NO before iOS 17.4, which cannot open a menu from code.
BOOL BBShowPickMenu(UIView *host, CGRect key, NSArray<NSString *> *titles, NSInteger picked);
// -1 while it is open, -2 once it closed without a pick, else the pick.
NSInteger BBTakePickMenu(void);
void BBClosePickMenu(void);
