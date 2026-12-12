#import "DPRootController.h"
#import "SettingsController.h"

@implementation DPRootController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Device Profile";

    SettingsController *settings = [[SettingsController alloc] init];
    [self addChildViewController:settings];
    settings.view.frame = self.view.bounds;
    settings.view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:settings.view];
    [settings didMoveToParentViewController:self];
}

@end
