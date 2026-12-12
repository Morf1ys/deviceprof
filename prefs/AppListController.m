#import "AppListController.h"
#import "ProfileManager.h"

// приватні API iOS
@interface LSApplicationProxy : NSObject
@property (nonatomic, readonly) NSString *applicationIdentifier;
@property (nonatomic, readonly) NSString *applicationType;
- (NSString *)localizedName;
@end

@interface LSApplicationWorkspace : NSObject
+ (instancetype)defaultWorkspace;
- (NSArray<LSApplicationProxy *> *)allInstalledApplications;
@end

@interface AppListController ()
@property (nonatomic, strong) NSArray<LSApplicationProxy *> *apps;
@end

@implementation AppListController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Apps";

    LSApplicationWorkspace *workspace = [NSClassFromString(@"LSApplicationWorkspace") defaultWorkspace];
    NSMutableArray<LSApplicationProxy *> *userApps = [NSMutableArray array];
    for (LSApplicationProxy *app in [workspace allInstalledApplications]) {
        // лише встановлені користувачем, без системних
        if ([app.applicationType isEqualToString:@"User"] && app.applicationIdentifier) {
            [userApps addObject:app];
        }
    }

    self.apps = [userApps sortedArrayUsingComparator:^NSComparisonResult(LSApplicationProxy *a, LSApplicationProxy *b) {
        NSString *first = [a localizedName] ?: a.applicationIdentifier;
        NSString *second = [b localizedName] ?: b.applicationIdentifier;
        return [first localizedCaseInsensitiveCompare:second];
    }];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.apps.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"App"];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"App"];
    }

    LSApplicationProxy *app = self.apps[indexPath.row];
    cell.textLabel.text = [app localizedName] ?: app.applicationIdentifier;
    cell.detailTextLabel.text = app.applicationIdentifier;
    BOOL selected = [[ProfileManager sharedManager].selectedApps containsObject:app.applicationIdentifier];
    cell.accessoryType = selected ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];

    ProfileManager *manager = [ProfileManager sharedManager];
    NSString *bundleID = self.apps[indexPath.row].applicationIdentifier;
    NSMutableArray<NSString *> *selected = [manager.selectedApps mutableCopy];
    if ([selected containsObject:bundleID]) {
        [selected removeObject:bundleID];
    } else {
        [selected addObject:bundleID];
    }
    manager.selectedApps = selected;
    [manager saveProfile];
    [tableView reloadRowsAtIndexPaths:@[indexPath] withRowAnimation:UITableViewRowAnimationNone];
}

@end
