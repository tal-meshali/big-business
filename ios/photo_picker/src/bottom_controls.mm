#import "bottom_controls.h"

#import <UIKit/UIGestureRecognizerSubclass.h>

// Observe without competing with UITabBar's own interactive glass gesture.
// UIKit can select the nearest tab even after a finger leaves the bar.
@interface BBDockTouch : UIGestureRecognizer
@property(nonatomic, weak) BBBottomRow *row;
@property(nonatomic, weak) UITouch *finger;
@property(nonatomic, weak) UITabBarItem *previous;
@property(nonatomic) BOOL cancelled;
@end

@implementation BBDockTouch
- (BOOL)canBePreventedByGestureRecognizer:(UIGestureRecognizer *)other { return NO; }
- (BOOL)canPreventGestureRecognizer:(UIGestureRecognizer *)other { return NO; }

- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
	if (self.finger) return;
	self.finger = touches.anyObject;
	self.previous = ((UITabBar *)self.view).selectedItem;
	self.cancelled = NO;
}

- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
	if (![touches containsObject:self.finger]) return;
	[self finish:!CGRectContainsPoint(self.view.bounds, [self.finger locationInView:self.view])];
}

- (void)touchesCancelled:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
	[self finish:YES];
}

- (void)finish:(BOOL)cancelled {
	self.finger = nil;
	self.cancelled = cancelled;
	if (cancelled) {
		self.row.pending = -1;
		UITabBar *bar = (UITabBar *)self.view;
		UITabBarItem *previous = self.previous;
		dispatch_async(dispatch_get_main_queue(), ^{
			if (self.cancelled) bar.selectedItem = previous;
			self.cancelled = NO;
		});
	}
	self.state = UIGestureRecognizerStateFailed;
}
@end

@interface BBBottomRow () <UITabBarDelegate>
@property(nonatomic, strong) BBDockTouch *touch;
@end

@implementation BBBottomRow

- (instancetype)initWithFrame:(CGRect)frame dock:(BOOL)dock items:(NSArray<NSDictionary *> *)items {
	self = [super initWithFrame:frame];
	if (!self) return nil;
	_pending = -1;
	self.overrideUserInterfaceStyle = dock ? UIUserInterfaceStyleDark : UIUserInterfaceStyleLight;
	UIColor *gold = [UIColor colorWithRed:1 green:0.78 blue:0.24 alpha:1];
	if (dock) {
		// Let UIKit own the selection gesture, glass indicator and VoiceOver.
		UITabBar *bar = [[UITabBar alloc] initWithFrame:self.bounds];
		bar.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
		bar.itemPositioning = UITabBarItemPositioningFill;
		bar.tintColor = gold;
		NSMutableArray<UITabBarItem *> *tabs = [NSMutableArray array];
		for (NSDictionary *item in items) {
			UITabBarItem *tab = [[UITabBarItem alloc] initWithTitle:item[@"title"]
				image:[UIImage systemImageNamed:item[@"symbol"]] tag:[item[@"index"] integerValue]];
			tab.enabled = [item[@"enabled"] boolValue];
			tab.accessibilityIdentifier = [@"bb.bottom." stringByAppendingString:item[@"title"]];
			NSString *count = item[@"badge"];
			tab.badgeValue = count.length ? count : nil;
			[tabs addObject:tab];
		}
		bar.items = tabs;
		bar.delegate = self;
		self.touch = [[BBDockTouch alloc] initWithTarget:nil action:nil];
		self.touch.row = self;
		self.touch.delaysTouchesEnded = NO;
		self.touch.cancelsTouchesInView = NO;
		[bar addGestureRecognizer:self.touch];
		[self addSubview:bar];
		return self;
	}
	for (NSDictionary *item in items) {
		BOOL primary = [item[@"primary"] boolValue];
		NSString *title = item[@"title"];
		UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
		button.tag = [item[@"index"] integerValue];
		button.accessibilityLabel = title;
		button.accessibilityIdentifier = [@"bb.bottom." stringByAppendingString:title];
		CGFloat width = self.bounds.size.width;
		button.frame = CGRectMake(width * [item[@"x"] doubleValue], 0,
			width * [item[@"width"] doubleValue], self.bounds.size.height);
		if (@available(iOS 15.0, *)) {
			UIButtonConfiguration *config;
			if (@available(iOS 26.0, *)) {
				config = primary ? [UIButtonConfiguration prominentGlassButtonConfiguration] : [UIButtonConfiguration glassButtonConfiguration];
			} else {
				config = primary ? [UIButtonConfiguration filledButtonConfiguration] : [UIButtonConfiguration tintedButtonConfiguration];
			}
			if (primary) {
				config.baseBackgroundColor = gold;
			} else {
				// Keep ink legible on the lobby's dark rays and on the table.
				config.background.backgroundColor = [UIColor colorWithRed:1 green:0.98 blue:0.92 alpha:0.94];
			}
			config.baseForegroundColor = [UIColor colorWithRed:0.09 green:0.06 blue:0.2 alpha:1];
			config.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
			config.contentInsets = NSDirectionalEdgeInsetsMake(0, 3, 0, 3);
			config.title = title;
			config.titleTextAttributesTransformer = ^NSDictionary *(NSDictionary *attributes) {
				NSMutableDictionary *result = attributes.mutableCopy;
				UIFont *font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
				result[NSFontAttributeName] = [UIFontMetrics.defaultMetrics scaledFontForFont:font maximumPointSize:19];
				return result;
			};
			button.configuration = config;
		} else {
			[button setTitle:title forState:UIControlStateNormal];
			button.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
			[button setTitleColor:UIColor.labelColor forState:UIControlStateNormal];
			[button setTitleColor:UIColor.systemGrayColor forState:UIControlStateDisabled];
			button.backgroundColor = primary ? gold : UIColor.secondarySystemBackgroundColor;
			button.layer.cornerRadius = button.bounds.size.height / 2;
		}
		button.titleLabel.adjustsFontSizeToFitWidth = YES;
		button.titleLabel.minimumScaleFactor = 0.72;
		button.enabled = [item[@"enabled"] boolValue];
		[button addTarget:self action:@selector(tapped:) forControlEvents:UIControlEventTouchUpInside];
		[self addSubview:button];
	}
	return self;
}

// Godot polls every frame. Keep intermediate selections private until lift.
- (NSInteger)pending {
	return self.touch.finger || self.touch.cancelled ? -1 : _pending;
}

// Only a committed selection opens a sheet. Preserve the Godot index even
// when remote configuration removes Shop from the middle of the bar.
- (void)tabBar:(UITabBar *)tabBar didSelectItem:(UITabBarItem *)item {
	if (!self.touch.cancelled && item.enabled && self.pending < 0) self.pending = item.tag;
}

- (void)tapped:(UIButton *)sender {
	if (sender.enabled && self.pending < 0) self.pending = sender.tag;
}
@end
