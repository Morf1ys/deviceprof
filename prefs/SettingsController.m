#import "SettingsController.h"
#import "ProfileManager.h"
#import "AppListController.h"

@interface SettingsController ()
@property (nonatomic, strong) ProfileManager *profileManager;
@end

@implementation SettingsController

static NSString *const kCellIdentifier = @"Cell";

- (instancetype)init {
    self = [super initWithStyle:UITableViewStyleGrouped];
    if (self) {
        _profileManager = [ProfileManager sharedManager];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Device Profile";
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.tableView reloadData]; // оновити кількість вибраних програм
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 4;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return section == 1 ? 2 : 1;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (section == 0) return @"Spoofing Status";
    if (section == 1) return @"Device Profile";
    if (section == 2) return @"Apps";
    return @"Actions";
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 2) return @"Після змін повністю закрийте вибрані програми та відкрийте знову.";
    return nil;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:kCellIdentifier];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1
                                      reuseIdentifier:kCellIdentifier];
    }

    // скидаємо стан перевикористаної комірки
    cell.accessoryView = nil;
    cell.accessoryType = UITableViewCellAccessoryNone;
    cell.detailTextLabel.text = nil;
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;

    if (indexPath.section == 0) {
        cell.textLabel.text = @"Spoofing Enabled";
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        UISwitch *switchView = [[UISwitch alloc] initWithFrame:CGRectZero];
        switchView.on = self.profileManager.isSpoofing;
        [switchView addTarget:self
                       action:@selector(spoofingSwitchChanged:)
             forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = switchView;
    } else if (indexPath.section == 1) {
        if (indexPath.row == 0) {
            cell.textLabel.text = @"Device Model";
            cell.detailTextLabel.text = [ProfileManager modelNames][self.profileManager.selectedModel];
        } else {
            cell.textLabel.text = @"iOS Version";
            cell.detailTextLabel.text = self.profileManager.selectedVersion;
        }
    } else if (indexPath.section == 2) {
        cell.textLabel.text = @"Select Apps";
        cell.detailTextLabel.text = [NSString stringWithFormat:@"%lu",
                                     (unsigned long)self.profileManager.selectedApps.count];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    } else {
        cell.textLabel.text = @"Reset to Defaults";
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];

    if (indexPath.section == 1) {
        if (indexPath.row == 0) {
            [self showModelPickerFromIndexPath:indexPath];
        } else {
            [self showVersionPickerFromIndexPath:indexPath];
        }
    } else if (indexPath.section == 2) {
        [self.navigationController pushViewController:[[AppListController alloc] init] animated:YES];
    } else if (indexPath.section == 3) {
        [self resetProfile];
    }
}

- (void)spoofingSwitchChanged:(UISwitch *)sender {
    self.profileManager.isSpoofing = sender.on;
    [self.profileManager saveProfile];
}

- (void)showModelPickerFromIndexPath:(NSIndexPath *)indexPath {
    [self showPickerWithTitle:@"Select Model"
                      options:[ProfileManager modelBoards]
                    indexPath:indexPath
                      handler:^(NSString *model) {
        self.profileManager.selectedModel = model;
    }];
}

- (void)showVersionPickerFromIndexPath:(NSIndexPath *)indexPath {
    [self showPickerWithTitle:@"Select iOS Version"
                      options:[ProfileManager versionBuilds]
                    indexPath:indexPath
                      handler:^(NSString *version) {
        self.profileManager.selectedVersion = version;
    }];
}

- (void)showPickerWithTitle:(NSString *)title
                    options:(NSDictionary<NSString *, NSString *> *)options
                  indexPath:(NSIndexPath *)indexPath
                    handler:(void (^)(NSString *value))handler {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title
                                                                   message:nil
                                                            preferredStyle:UIAlertControllerStyleActionSheet];

    NSArray *keys = [options.allKeys sortedArrayUsingSelector:@selector(localizedStandardCompare:)];
    for (NSString *key in keys) {
        NSString *name = [ProfileManager modelNames][key];
        NSString *label = name ? [NSString stringWithFormat:@"%@ (%@)", name, key] : key;
        [alert addAction:[UIAlertAction actionWithTitle:label
                                                  style:UIAlertActionStyleDefault
                                                handler:^(UIAlertAction *action) {
            handler(key);
            [self.profileManager saveProfile];
            [self.tableView reloadData];
        }]];
    }
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];

    UITableViewCell *cell = [self.tableView cellForRowAtIndexPath:indexPath];
    alert.popoverPresentationController.sourceView = cell;
    alert.popoverPresentationController.sourceRect = cell.bounds;

    [self presentViewController:alert animated:YES completion:nil];
}

- (void)resetProfile {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Reset Profile"
                                                                   message:@"Are you sure you want to reset to default settings?"
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Reset"
                                              style:UIAlertActionStyleDestructive
                                            handler:^(UIAlertAction *action) {
        [self.profileManager resetToDefaults];
        [self.tableView reloadData];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

@end

