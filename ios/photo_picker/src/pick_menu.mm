#import "pick_menu.h"

static const NSInteger kOpen = -1, kClosed = -2;

// Unseen, over the drawn key: the menu grows out of it and stays clear of it.
@interface BBPickButton : UIButton
@property(nonatomic) NSInteger answer;
@end

static BBPickButton *current = nil;

@implementation BBPickButton
- (void)contextMenuInteraction:(UIContextMenuInteraction *)interaction
		willEndForConfiguration:(UIContextMenuConfiguration *)configuration
		animator:(id<UIContextMenuInteractionAnimating>)animator {
	[super contextMenuInteraction:interaction willEndForConfiguration:configuration animator:animator];
	// A pick's own handler may run after this, so closing alone waits a turn.
	dispatch_async(dispatch_get_main_queue(), ^{ if (self.answer == kOpen) self.answer = kClosed; });
	void (^gone)(void) = ^{ [self removeFromSuperview]; };
	if (animator) [animator addCompletion:gone];
	else gone();
}
@end

BOOL BBShowPickMenu(UIView *host, CGRect key, NSArray<NSString *> *titles, NSInteger picked) {
	if (@available(iOS 17.4, *)) {
		BBClosePickMenu();
		BBPickButton *button = [[BBPickButton alloc] initWithFrame:key];
		button.answer = kOpen;
		// The sheets are light, whatever the phone is set to.
		button.overrideUserInterfaceStyle = UIUserInterfaceStyleLight;
		button.accessibilityElementsHidden = YES;
		NSMutableArray<UIAction *> *rows = [NSMutableArray array];
		__weak BBPickButton *weak = button;
		[titles enumerateObjectsUsingBlock:^(NSString *title, NSUInteger i, BOOL *stop) {
			UIAction *row = [UIAction actionWithTitle:title image:nil identifier:nil handler:^(UIAction *action) { weak.answer = i; }];
			row.state = (NSInteger)i == picked ? UIMenuElementStateOn : UIMenuElementStateOff;
			[rows addObject:row];
		}];
		button.menu = [UIMenu menuWithTitle:@"" image:nil identifier:nil options:UIMenuOptionsSingleSelection children:rows];
		button.showsMenuAsPrimaryAction = YES;
		[host addSubview:button];
		current = button;
		[button performPrimaryAction];
		return YES;
	}
	return NO;
}

NSInteger BBTakePickMenu(void) {
	if (!current) return kClosed;
	NSInteger answer = current.answer;
	if (answer != kOpen) current = nil;
	return answer;
}

void BBClosePickMenu(void) {
	BBPickButton *button = current;
	current = nil;
	[button.contextMenuInteraction dismissMenu];
}
