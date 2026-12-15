#import "SettingsController.h"
#import "ProfileManager.h"
#import "AppListController.h"

@interface SettingsController () <UITextFieldDelegate>
@property (nonatomic, strong) ProfileManager *profileManager;
@end

#pragma mark - Генератори випадкових значень у правильному форматі

static NSString *DPRandomHexString(NSUInteger length, BOOL uppercase) {
    NSString *digits = uppercase ? @"0123456789ABCDEF" : @"0123456789abcdef";
    NSMutableString *result = [NSMutableString stringWithCapacity:length];
    for (NSUInteger i = 0; i < length; i++) {
        uint32_t idx = arc4random_uniform((uint32_t)digits.length);
        [result appendFormat:@"%C", [digits characterAtIndex:idx]];
    }
    return result;
}

// Apple-подібний серійний номер: 12 символів, без неоднозначних I/O/0/1.
static NSString *DPRandomSerialNumber(void) {
    NSString *charset = @"ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
    NSMutableString *result = [NSMutableString stringWithCapacity:12];
    for (NSUInteger i = 0; i < 12; i++) {
        uint32_t idx = arc4random_uniform((uint32_t)charset.length);
        [result appendFormat:@"%C", [charset characterAtIndex:idx]];
    }
    return result;
}

// Коректний IMEI (15 цифр) з дійсною контрольною цифрою за алгоритмом Луна.
static NSString *DPRandomIMEI(void) {
    int digits[15];
    for (int i = 0; i < 14; i++) {
        digits[i] = (int)arc4random_uniform(10);
    }
    int sum = 0;
    for (int i = 0; i < 14; i++) {
        int d = digits[i];
        if (i % 2 == 1) {
            d *= 2;
            if (d > 9) d -= 9;
        }
        sum += d;
    }
    digits[14] = (10 - (sum % 10)) % 10;

    NSMutableString *result = [NSMutableString stringWithCapacity:15];
    for (int i = 0; i < 15; i++) {
        [result appendFormat:@"%d", digits[i]];
    }
    return result;
}

// MAC-адреса з увімкненим бітом "локально адмініструється", щоб не збігатися
// з реальними адресами виробників.
static NSString *DPRandomMACAddress(void) {
    uint8_t bytes[6];
    for (int i = 0; i < 6; i++) {
        bytes[i] = (uint8_t)arc4random_uniform(256);
    }
    bytes[0] = (uint8_t)((bytes[0] & 0xFC) | 0x02);
    return [NSString stringWithFormat:@"%02X:%02X:%02X:%02X:%02X:%02X",
            bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5]];
}

@implementation SettingsController

static NSString *const kCellIdentifier = @"Cell";

// Порядок рядків секції "Identifiers"
typedef NS_ENUM(NSInteger, DPIdentifierRow) {
    DPIdentifierRowSerial = 0,
    DPIdentifierRowUDID,
    DPIdentifierRowIDFV,
    DPIdentifierRowIMEI,
    DPIdentifierRowMAC,
    DPIdentifierRowCount
};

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
    [self.tableView reloadData]; // оновити кількість вибраних програм і значення ідентифікаторів
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 5;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (section == 1) return 2;
    if (section == 3) return DPIdentifierRowCount;
    return 1;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (section == 0) return @"Spoofing Status";
    if (section == 1) return @"Device Profile";
    if (section == 2) return @"Apps";
    if (section == 3) return @"Identifiers";
    return @"Actions";
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 2) return @"Після змін повністю закрийте вибрані програми та відкрийте знову.";
    if (section == 3) return @"Залиште поле порожнім, щоб не підміняти це значення.";
    return nil;
}

- (NSString *)labelForIdentifierRow:(DPIdentifierRow)row {
    switch (row) {
        case DPIdentifierRowSerial: return @"Serial Number";
        case DPIdentifierRowUDID: return @"UDID";
        case DPIdentifierRowIDFV: return @"IDFV";
        case DPIdentifierRowIMEI: return @"IMEI";
        case DPIdentifierRowMAC: return @"MAC Address";
        default: return @"";
    }
}

- (NSString *)valueForIdentifierRow:(DPIdentifierRow)row {
    switch (row) {
        case DPIdentifierRowSerial: return self.profileManager.serialNumber;
        case DPIdentifierRowUDID: return self.profileManager.udid;
        case DPIdentifierRowIDFV: return self.profileManager.idfv;
        case DPIdentifierRowIMEI: return self.profileManager.imei;
        case DPIdentifierRowMAC: return self.profileManager.macAddress;
        default: return @"";
    }
}

- (void)setValue:(NSString *)value forIdentifierRow:(DPIdentifierRow)row {
    switch (row) {
        case DPIdentifierRowSerial: self.profileManager.serialNumber = value; break;
        case DPIdentifierRowUDID: self.profileManager.udid = value; break;
        case DPIdentifierRowIDFV: self.profileManager.idfv = value; break;
        case DPIdentifierRowIMEI: self.profileManager.imei = value; break;
        case DPIdentifierRowMAC: self.profileManager.macAddress = value; break;
        default: break;
    }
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
    } else if (indexPath.section == 3) {
        DPIdentifierRow row = (DPIdentifierRow)indexPath.row;
        cell.textLabel.text = [self labelForIdentifierRow:row];
        NSString *value = [self valueForIdentifierRow:row];
        cell.detailTextLabel.text = value.length ? value : @"Not set";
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
        [self showIdentifierOptionsForRow:(DPIdentifierRow)indexPath.row indexPath:indexPath];
    } else if (indexPath.section == 4) {
        [self resetProfile];
    }
}

- (void)spoofingSwitchChanged:(UISwitch *)sender {
    self.profileManager.isSpoofing = sender.on;
    [self.profileManager saveProfile];
}

#pragma mark - Identifiers

- (NSString *)randomValueForIdentifierRow:(DPIdentifierRow)row {
    switch (row) {
        case DPIdentifierRowSerial: return DPRandomSerialNumber();
        case DPIdentifierRowUDID: return DPRandomHexString(40, NO);
        case DPIdentifierRowIDFV: return [[NSUUID UUID] UUIDString];
        case DPIdentifierRowIMEI: return DPRandomIMEI();
        case DPIdentifierRowMAC: return DPRandomMACAddress();
        default: return @"";
    }
}

- (void)showIdentifierOptionsForRow:(DPIdentifierRow)row indexPath:(NSIndexPath *)indexPath {
    NSString *label = [self labelForIdentifierRow:row];
    NSString *currentValue = [self valueForIdentifierRow:row];

    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:label
                                                                    message:currentValue.length ? currentValue : @"Not set"
                                                             preferredStyle:UIAlertControllerStyleActionSheet];

    [sheet addAction:[UIAlertAction actionWithTitle:@"Generate Random"
                                              style:UIAlertActionStyleDefault
                                            handler:^(UIAlertAction *action) {
        NSString *value = [self randomValueForIdentifierRow:row];
        [self setValue:value forIdentifierRow:row];
        [self.profileManager saveProfile];
        [self.tableView reloadData];
    }]];

    [sheet addAction:[UIAlertAction actionWithTitle:@"Enter Manually"
                                              style:UIAlertActionStyleDefault
                                            handler:^(UIAlertAction *action) {
        [self showIdentifierEditorForRow:row];
    }]];

    if (currentValue.length > 0) {
        [sheet addAction:[UIAlertAction actionWithTitle:@"Clear"
                                                  style:UIAlertActionStyleDestructive
                                                handler:^(UIAlertAction *action) {
            [self setValue:@"" forIdentifierRow:row];
            [self.profileManager saveProfile];
            [self.tableView reloadData];
        }]];
    }

    [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];

    UITableViewCell *cell = [self.tableView cellForRowAtIndexPath:indexPath];
    sheet.popoverPresentationController.sourceView = cell;
    sheet.popoverPresentationController.sourceRect = cell.bounds;

    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)showIdentifierEditorForRow:(DPIdentifierRow)row {
    NSString *label = [self labelForIdentifierRow:row];
    NSString *currentValue = [self valueForIdentifierRow:row];

    UIAlertController *alert = [UIAlertController alertControllerWithTitle:label
                                                                   message:[self hintForIdentifierRow:row]
                                                            preferredStyle:UIAlertControllerStyleAlert];

    [alert addTextFieldWithConfigurationHandler:^(UITextField *textField) {
        textField.text = currentValue;
        textField.placeholder = label;
        textField.autocapitalizationType = UITextAutocapitalizationTypeNone;
        textField.autocorrectionType = UITextAutocorrectionTypeNo;
        textField.clearButtonMode = UITextFieldViewModeWhileEditing;
    }];

    __weak UIAlertController *weakAlert = alert;
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Save"
                                              style:UIAlertActionStyleDefault
                                            handler:^(UIAlertAction *action) {
        NSString *text = weakAlert.textFields.firstObject.text ?: @"";
        text = [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];

        if (text.length > 0 && ![self identifierRow:row isValidValue:text]) {
            [self showInvalidFormatAlertForRow:row];
            return;
        }

        [self setValue:text forIdentifierRow:row];
        [self.profileManager saveProfile];
        [self.tableView reloadData];
    }]];

    [self presentViewController:alert animated:YES completion:nil];
}

- (NSString *)hintForIdentifierRow:(DPIdentifierRow)row {
    switch (row) {
        case DPIdentifierRowSerial: return @"До 19 символів";
        case DPIdentifierRowUDID: return @"40 hex-символів";
        case DPIdentifierRowIDFV: return @"Формат UUID: 8-4-4-4-12";
        case DPIdentifierRowIMEI: return @"Рівно 15 цифр";
        case DPIdentifierRowMAC: return @"Формат XX:XX:XX:XX:XX:XX";
        default: return nil;
    }
}

- (void)showInvalidFormatAlertForRow:(DPIdentifierRow)row {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Невірний формат"
                                                                   message:[self hintForIdentifierRow:row]
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

// Та сама валідація, що й у Tweak.xm (validateImei/validateMac/validateUdid/validateIdfv),
// щоб користувач одразу бачив помилку, а не тихе ігнорування значення під час роботи твіка.
- (BOOL)identifierRow:(DPIdentifierRow)row isValidValue:(NSString *)value {
    switch (row) {
        case DPIdentifierRowSerial:
            return value.length <= 19;
        case DPIdentifierRowUDID:
            return [self string:value matchesHexOfLength:40];
        case DPIdentifierRowIDFV:
            return [self stringIsUUIDFormat:value];
        case DPIdentifierRowIMEI:
            return [self stringIsDigitsOfLength:value length:15];
        case DPIdentifierRowMAC:
            return [self stringIsMacAddress:value];
        default:
            return YES;
    }
}

- (BOOL)string:(NSString *)value matchesHexOfLength:(NSUInteger)length {
    if (value.length != length) return NO;
    NSCharacterSet *hex = [NSCharacterSet characterSetWithCharactersInString:@"0123456789abcdefABCDEF"];
    return [[value stringByTrimmingCharactersInSet:hex] length] == 0;
}

- (BOOL)stringIsDigitsOfLength:(NSString *)value length:(NSUInteger)length {
    if (value.length != length) return NO;
    NSCharacterSet *digits = [NSCharacterSet decimalDigitCharacterSet];
    return [[value stringByTrimmingCharactersInSet:digits] length] == 0;
}

- (BOOL)stringIsUUIDFormat:(NSString *)value {
    if (value.length != 36) return NO;
    if ([value characterAtIndex:8] != '-' || [value characterAtIndex:13] != '-' ||
        [value characterAtIndex:18] != '-' || [value characterAtIndex:23] != '-') {
        return NO;
    }
    NSCharacterSet *hex = [NSCharacterSet characterSetWithCharactersInString:@"0123456789abcdefABCDEF-"];
    return [[value stringByTrimmingCharactersInSet:hex] length] == 0;
}

- (BOOL)stringIsMacAddress:(NSString *)value {
    if (value.length != 17) return NO;
    for (NSUInteger i = 0; i < 17; i++) {
        unichar c = [value characterAtIndex:i];
        BOOL isColonPosition = (i == 2 || i == 5 || i == 8 || i == 11 || i == 14);
        if (isColonPosition) {
            if (c != ':') return NO;
        } else {
            BOOL isHex = (c >= '0' && c <= '9') || (c >= 'a' && c <= 'f') || (c >= 'A' && c <= 'F');
            if (!isHex) return NO;
        }
    }
    return YES;
}

#pragma mark - Model / Version pickers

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
