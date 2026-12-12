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
            @"iPhone15,2": @"D73AP",
            @"iPhone15,3": @"D74AP"
        };
    });
    return boards;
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
            @"17.4": @"21E219"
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

- (void)loadProfile {
    NSDictionary *profile = [NSDictionary dictionaryWithContentsOfFile:kProfilePath];
    if (!profile) return;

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
}

- (void)saveProfile {
    NSDictionary *profile = @{
        @"model": self.selectedModel,
        @"version": self.selectedVersion,
        @"spoofing": @(self.isSpoofing),
        @"apps": self.selectedApps
    };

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
    [self saveProfile];
}

@end

