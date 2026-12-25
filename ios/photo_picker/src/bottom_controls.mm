#import "bottom_controls.h"

#import <UIKit/UIGestureRecognizerSubclass.h>

// Observe without competing with UITabBar's own interactive glass gesture.
// UIKit can select the nearest tab even after a finger leaves the bar.
@interface BBDockTouch : UIGestureRecognizer
@property(nonatomic, weak) BBBottomRow *row;
@property(nonatomic, weak) UITouch *finger;
@property(nonatomic, weak) UITabBarItem *previous;
@property(nonatomic) BOOL cancelled;
// Before iOS 26 the bar has no sliding selection. This one follows the finger.
@property(nonatomic, weak) UITabBarItem *over;
@property(nonatomic) BOOL slid;
@property(nonatomic, strong) UIView *pill;
@end

static BOOL haptics = YES;
void BBSetHaptics(BOOL on) { haptics = on; }

void BBSelectionTick(void) {
	if (!haptics) return;
	static UISelectionFeedbackGenerator *generator;
	if (!generator) generator = [UISelectionFeedbackGenerator new];
	[generator selectionChanged];
	[generator prepare];
}

@implementation BBDockTouch
- (BOOL)canBePreventedByGestureRecognizer:(UIGestureRecognizer *)other { return NO; }
- (BOOL)canPreventGestureRecognizer:(UIGestureRecognizer *)other { return NO; }

- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
	if (self.finger) return;
	self.finger = touches.anyObject;
	self.previous = ((UITabBar *)self.view).selectedItem;
	self.cancelled = NO;
	self.slid = NO;
	self.over = [self itemAt:[self.finger locationInView:self.view]];
}

- (UITabBarItem *)itemAt:(CGPoint)point {
	UITabBar *bar = (UITabBar *)self.view;
	if (!CGRectContainsPoint(bar.bounds, point) || !bar.items.count) return nil;
	NSInteger count = bar.items.count;
	NSInteger index = MIN(count - 1, (NSInteger)(point.x / bar.bounds.size.width * count));
	if (bar.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionRightToLeft) index = count - 1 - index;
	return bar.items[index];
}

- (void)touchesMoved:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
	if (@available(iOS 26.0, *)) return; // UIKit slides its own glass.
	if (![touches containsObject:self.finger]) return;
	UITabBar *bar = (UITabBar *)self.view;
	CGPoint point = [self.finger locationInView:bar];
	UITabBarItem *item = [self itemAt:point];
	if (item != self.over) {
		self.slid = YES;
		self.over = item;
		bar.selectedItem = item.enabled ? item : self.previous;
		if (item.enabled) BBSelectionTick();
	}
	if (!self.slid) return;
	if (!self.pill) {
		self.pill = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 64, 34)];
		self.pill.backgroundColor = [UIColor colorWithRed:0.72 green:0.68 blue:0.9 alpha:0.28];
		self.pill.layer.cornerRadius = 17;
		self.pill.userInteractionEnabled = NO;
		self.pill.alpha = 0;
		[self.row insertSubview:self.pill belowSubview:bar];
	}
	CGFloat half = bar.bounds.size.width / bar.items.count / 2;
	self.pill.center = CGPointMake(MIN(MAX(point.x, half), bar.bounds.size.width - half), 18);
	[self showPill:item.enabled];
}

- (void)showPill:(BOOL)shown {
	[UIView animateWithDuration:0.15 delay:0 options:UIViewAnimationOptionBeginFromCurrentState
		animations:^{ self.pill.alpha = shown ? 1 : 0; } completion:nil];
}

- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
	if (![touches containsObject:self.finger]) return;
	[self finish:!CGRectContainsPoint(self.view.bounds, [self.finger locationInView:self.view])];
}

- (void)touchesCancelled:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
	if (![touches containsObject:self.finger]) return;
	[self finish:YES];
}

- (void)finish:(BOOL)cancelled {
	self.finger = nil;
	self.cancelled = cancelled;
	[self showPill:NO];
	if (self.slid && !cancelled && self.over.enabled) {
		// The button first touched still tracks the finger; its own late
		// selection is ignored while `slid` is set.
		self.row.pending = self.over.tag;
	}
	if (self.slid) dispatch_async(dispatch_get_main_queue(), ^{ if (!self.finger) self.slid = NO; });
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
		if (@available(iOS 26.0, *)) {
		} else {
			// The game's own round bar stays behind this one (native_bottom.gd).
			UITabBarAppearance *look = [UITabBarAppearance new];
			[look configureWithTransparentBackground];
			// The system's grey is too faint on violet.
			UIColor *lilac = [UIColor colorWithRed:0.82 green:0.79 blue:0.95 alpha:1];
			look.stackedLayoutAppearance.normal.iconColor = lilac;
			look.stackedLayoutAppearance.normal.titleTextAttributes = @{NSForegroundColorAttributeName: lilac};
			bar.standardAppearance = look;
		}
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

- (BOOL)updateFrame:(CGRect)frame items:(NSArray<NSDictionary *> *)items {
	UITabBar *bar = (UITabBar *)self.touch.view;
	if (!bar || bar.items.count != items.count) return NO;
	for (NSUInteger i = 0; i < items.count; i++) {
		if (bar.items[i].tag != [items[i][@"index"] integerValue] || ![bar.items[i].title isEqualToString:items[i][@"title"]]) return NO;
	}
	self.frame = frame;
	for (NSUInteger i = 0; i < items.count; i++) {
		UITabBarItem *tab = bar.items[i];
		BOOL enabled = [items[i][@"enabled"] boolValue];
		if (tab.enabled != enabled) tab.enabled = enabled;
		if (!enabled && _pending == tab.tag) _pending = -1;
		NSString *count = [items[i][@"badge"] length] ? items[i][@"badge"] : nil;
		if (count != tab.badgeValue && ![count isEqualToString:tab.badgeValue]) tab.badgeValue = count;
	}
	return YES;
}

- (void)fadeIn {
	self.alpha = 0;
	[UIView animateWithDuration:0.2 delay:0 options:UIViewAnimationOptionAllowUserInteraction
		animations:^{ self.alpha = 1; } completion:nil];
}

- (void)fadeOut {
	self.userInteractionEnabled = NO;
	self.accessibilityElementsHidden = YES;
	[UIView animateWithDuration:0.12 animations:^{ self.alpha = 0; } completion:^(BOOL done) { [self removeFromSuperview]; }];
}

// Godot polls every frame. Keep intermediate selections private until lift.
- (NSInteger)pending {
	return self.touch.finger || self.touch.cancelled ? -1 : _pending;
}

// Only a committed selection opens a sheet. Preserve the Godot index even
// when remote configuration removes Shop from the middle of the bar.
- (void)tabBar:(UITabBar *)tabBar didSelectItem:(UITabBarItem *)item {
	if (!self.touch.cancelled && !self.touch.slid && item.enabled && self.pending < 0) self.pending = item.tag;
}

- (void)tapped:(UIButton *)sender {
	if (sender.enabled && self.pending < 0) self.pending = sender.tag;
}
@end
