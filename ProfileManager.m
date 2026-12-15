#import "ProfileManager.h"

static NSString *const kDefaultModel = @"iPhone11,8";
static NSString *const kDefaultVersion = @"17.0";
static NSString *const kProfilePath = @"/var/jb/var/mobile/Library/Preferences/com.jailbreak.deviceprofile.plist";

@implementation ProfileManager

+ (instancetype)sharedManager {
    static ProfileManager *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[self alloc] init];
    });
    return instance;
}

+ (NSDictionary<NSString *, NSString *> *)modelBoards {
    static NSDictionary *boards;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        boards = @{
            @"iPhone11,8": @"N841AP",
            @"iPhone12,1": @"N104AP",
            @"iPhone13,2": @"D53gAP",
            @"iPhone14,2": @"D63AP",
            @"iPhone14,5": @"D17AP",
            @"iPhone14,7": @"D27AP",
            @"iPhone15,2": @"D73AP",
            @"iPhone15,3": @"D74AP",
            @"iPhone15,4": @"D37AP",
            @"iPhone16,1": @"D83AP",
            @"iPhone16,2": @"D84AP",
            @"iPhone17,1": @"D93AP",
            @"iPhone17,2": @"D94AP",
            @"iPhone17,3": @"D47AP"
        };
    });
    return boards;
}

+ (NSDictionary<NSString *, NSString *> *)modelNames {
    static NSDictionary *names;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        names = @{
            @"iPhone11,8": @"iPhone XR",
            @"iPhone12,1": @"iPhone 11",
            @"iPhone13,2": @"iPhone 12",
            @"iPhone14,2": @"iPhone 13 Pro",
            @"iPhone14,5": @"iPhone 13",
            @"iPhone14,7": @"iPhone 14",
            @"iPhone15,2": @"iPhone 14 Pro",
            @"iPhone15,3": @"iPhone 14 Pro Max",
            @"iPhone15,4": @"iPhone 15",
            @"iPhone16,1": @"iPhone 15 Pro",
            @"iPhone16,2": @"iPhone 15 Pro Max",
            @"iPhone17,1": @"iPhone 16 Pro",
            @"iPhone17,2": @"iPhone 16 Pro Max",
            @"iPhone17,3": @"iPhone 16"
        };
    });
    return names;
}

+ (NSDictionary<NSString *, NSString *> *)versionBuilds {
    static NSDictionary *builds;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        builds = @{
            @"17.0": @"21A329",
            @"17.1": @"21B74",
            @"17.2": @"21C62",
            @"17.3": @"21D50",
            @"17.4": @"21E219",
            @"18.0": @"22A3354",
            @"18.1": @"22B83",
            @"18.2": @"22C152",
            @"18.3": @"22D63",
            @"18.4": @"22E240",
            @"18.5": @"22F76",
            @"18.6": @"22G86"
        };
    });
    return builds;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _selectedModel = kDefaultModel;
        _selectedVersion = kDefaultVersion;
        _isSpoofing = NO;
        _selectedApps = @[];
        _serialNumber = @"";
        _udid = @"";
        _idfv = @"";
        _imei = @"";
        _macAddress = @"";
        [self loadProfile];
    }
    return self;
}

- (NSString *)selectedBoard {
    return [ProfileManager modelBoards][self.selectedModel];
}

- (NSString *)selectedBuild {
    return [ProfileManager versionBuilds][self.selectedVersion];
}

// Повертає рядок із профілю лише якщо він справді NSString; інакше - defaultValue.
static NSString *DPStringOrDefault(NSDictionary *profile, NSString *key, NSString *defaultValue) {
    id value = profile[key];
    return [value isKindOfClass:[NSString class]] ? value : defaultValue;
}

- (void)loadProfile {
    NSDictionary *profile = [NSDictionary dictionaryWithContentsOfFile:kProfilePath];
    if (!profile) {
        NSLog(@"[DeviceProfile] немає доступних налаштувань: %@", kProfilePath);
        return;
    }

    NSString *model = profile[@"model"];
    if ([model isKindOfClass:[NSString class]] && [ProfileManager modelBoards][model]) {
        self.selectedModel = model;
    }

    NSString *version = profile[@"version"];
    if ([version isKindOfClass:[NSString class]] && [ProfileManager versionBuilds][version]) {
        self.selectedVersion = version;
    }

    self.isSpoofing = [profile[@"spoofing"] boolValue];

    NSArray *apps = profile[@"apps"];
    if ([apps isKindOfClass:[NSArray class]]) {
        self.selectedApps = apps;
    }

    self.serialNumber = DPStringOrDefault(profile, @"serial", @"");
    self.udid = DPStringOrDefault(profile, @"udid", @"");
    self.idfv = DPStringOrDefault(profile, @"idfv", @"");
    self.imei = DPStringOrDefault(profile, @"imei", @"");
    self.macAddress = DPStringOrDefault(profile, @"mac", @"");
}

- (void)saveProfile {
    NSMutableDictionary *profile = [NSMutableDictionary dictionaryWithDictionary:@{
        @"model": self.selectedModel ?: kDefaultModel,
        @"version": self.selectedVersion ?: kDefaultVersion,
        @"spoofing": @(self.isSpoofing),
        @"apps": self.selectedApps ?: @[]
    }];

    // Ніколи не передавати nil у writeToFile — це аварійно завершить програму.
    profile[@"serial"] = self.serialNumber ?: @"";
    profile[@"udid"] = self.udid ?: @"";
    profile[@"idfv"] = self.idfv ?: @"";
    profile[@"imei"] = self.imei ?: @"";
    profile[@"mac"] = self.macAddress ?: @"";

    [[NSFileManager defaultManager] createDirectoryAtPath:[kProfilePath stringByDeletingLastPathComponent]
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:nil];

    if (![profile writeToFile:kProfilePath atomically:YES]) {
        NSLog(@"[DeviceProfile] не вдалося зберегти %@", kProfilePath);
    }
}

- (void)resetToDefaults {
    self.selectedModel = kDefaultModel;
    self.selectedVersion = kDefaultVersion;
    self.isSpoofing = NO;
    self.serialNumber = @"";
    self.udid = @"";
    self.idfv = @"";
    self.imei = @"";
    self.macAddress = @"";
    [self saveProfile];
}

@end
