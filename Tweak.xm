#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <sys/sysctl.h>
#import <sys/utsname.h>
#import <mach/mach.h>
#import <IOKit/IOKitLib.h>
#import <substrate.h>
#import <errno.h>
#import <string.h>
#import <dlfcn.h>
#import <sys/socket.h>
#import <ifaddrs.h>
#import <net/if_dl.h>
#import <WebKit/WebKit.h>
#if __has_feature(ptrauth_calls)
#import <ptrauth.h>
#endif
#import "ProfileManager.h"

// Текстовий лог-файл твіка: дозволяє переглянути роботу спуфінгу без
// системного логування (яке на деяких джейлбрейках/версіях iOS не працює
// в терміналі). Відкривається у Filza як звичайний текстовий файл.
//
// У цей файл пишеться КОЖЕН запит програми до відомих нам полів
// ідентифікації (модель, версія, серійний номер, UDID, IDFV, IMEI, MAC) —
// разом з позначкою "ПІДМІНЕНО" чи "оригінал (не підмінюється)". Так можна
// точно побачити, які саме дані програма питає під час логіну/авторизації
// і які з них твік наразі не замінює.
static NSString *const kLogPath = @"/var/jb/var/mobile/Library/Logs/DeviceProfile.log";

static void DPLog(NSString *format, ...) {
    va_list args;
    va_start(args, format);
    NSString *message = [[NSString alloc] initWithFormat:format arguments:args];
    va_end(args);

    NSLog(@"%@", message);

    @try {
        NSDateFormatter *formatter = [[NSDateFormatter alloc] init];
        formatter.dateFormat = @"yyyy-MM-dd HH:mm:ss";
        NSString *line = [NSString stringWithFormat:@"%@ %@\n",
                          [formatter stringFromDate:[NSDate date]], message];
        NSData *data = [line dataUsingEncoding:NSUTF8StringEncoding];

        NSFileManager *fm = [NSFileManager defaultManager];
        NSString *dir = [kLogPath stringByDeletingLastPathComponent];
        [fm createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
        if (![fm fileExistsAtPath:kLogPath]) {
            [fm createFileAtPath:kLogPath contents:nil attributes:nil];
        }

        NSFileHandle *handle = [NSFileHandle fileHandleForWritingAtPath:kLogPath];
        if (handle) {
            [handle seekToEndOfFile];
            [handle writeData:data];
            [handle closeFile];
        }
    } @catch (NSException *exception) {
        // не даємо проблемі з логуванням завадити роботі самого твіка
    }
}

// значення кешуються один раз у %ctor, щоб у C-хуках не викликати Objective-C
static char gModel[32];
static char gBoard[32];
static char gVersion[16];
static char gBuild[16];
static char gRelease[16]; // версія ядра Darwin
static char gName[32];

// ідентифікатори пристрою (порожній рядок = не підмінювати це поле)
static char gSerial[32];
static char gUdid[48];
static char gImei[20];
static NSString *gIdfvString;

static uint8_t gMacBytes[6];
static BOOL gMacValid = NO;

static int writeSysctlString(const char *str, void *oldp, size_t *oldlenp) {
    size_t len = strlen(str) + 1;

    if (oldlenp) {
        if (oldp) {
            if (*oldlenp < len) {
                errno = ENOMEM;
                return -1;
            }
            memcpy(oldp, str, len);
        }
        *oldlenp = len;
    }
    return 0;
}

// sysctlbyname
static int (*orig_sysctlbyname)(const char *, void *, size_t *, void *, size_t);

static int hooked_sysctlbyname(const char *name, void *oldp, size_t *oldlenp, void *newp, size_t newlen) {
    if (name && !newp) {
        const char *value = NULL;
        BOOL known = NO;
        if (strcmp(name, "hw.machine") == 0 || strcmp(name, "hw.product") == 0) { value = gModel; known = YES; }
        else if (strcmp(name, "hw.model") == 0) { value = gBoard; known = YES; }
        else if (strcmp(name, "kern.osproductversion") == 0) { value = gVersion; known = YES; }
        else if (strcmp(name, "kern.osversion") == 0) { value = gBuild; known = YES; }
        else if (strcmp(name, "kern.osrelease") == 0) { value = gRelease; known = YES; }
        else if (strcmp(name, "hw.serialnumber") == 0) { value = gSerial; known = YES; }

        if (known) {
            DPLog(@"[DeviceProfile] sysctlbyname(%s) -> %s", name,
                  (value && value[0]) ? "ПІДМІНЕНО" : "оригінал (не підмінюється)");
        }

        if (value && value[0]) return writeSysctlString(value, oldp, oldlenp);
    }
    return orig_sysctlbyname(name, oldp, oldlenp, newp, newlen);
}

// sysctl з числовими ключами
static int (*orig_sysctl)(int *, u_int, void *, size_t *, void *, size_t);

static int hooked_sysctl(int *name, u_int namelen, void *oldp, size_t *oldlenp, void *newp, size_t newlen) {
    if (name && namelen == 2 && !newp) {
        const char *value = NULL;
        if (name[0] == CTL_HW && name[1] == HW_MACHINE) value = gModel;
        else if (name[0] == CTL_HW && name[1] == HW_MODEL) value = gBoard;
        else if (name[0] == CTL_KERN && name[1] == KERN_OSVERSION) value = gBuild;
        else if (name[0] == CTL_KERN && name[1] == KERN_OSRELEASE) value = gRelease;

        if (value && value[0]) return writeSysctlString(value, oldp, oldlenp);
    }
    return orig_sysctl(name, namelen, oldp, oldlenp, newp, newlen);
}

// uname: так модель читає більшість програм
static int (*orig_uname)(struct utsname *);

static int hooked_uname(struct utsname *u) {
    int result = orig_uname(u);
    if (result == 0 && u && gModel[0]) {
        strlcpy(u->machine, gModel, sizeof(u->machine));
        if (gRelease[0]) strlcpy(u->release, gRelease, sizeof(u->release));
    }
    return result;
}

// IOKit
static CFTypeRef (*orig_IORegistryEntryCreateCFProperty)(io_registry_entry_t, CFStringRef, CFAllocatorRef, IOOptionBits);

static CFTypeRef hooked_IORegistryEntryCreateCFProperty(io_registry_entry_t entry, CFStringRef key, CFAllocatorRef allocator, IOOptionBits options) {
    if (key && IOObjectConformsTo(entry, "IOPlatformExpertDevice")) {
        if (gModel[0] && CFEqual(key, CFSTR("model"))) {
            return CFDataCreate(allocator, (const UInt8 *)gModel, strlen(gModel) + 1);
        }
        if (gSerial[0] && CFEqual(key, CFSTR("IOPlatformSerialNumber"))) {
            DPLog(@"[DeviceProfile] IOKit(IOPlatformSerialNumber) -> ПІДМІНЕНО");
            return CFStringCreateWithCString(kCFAllocatorDefault, gSerial, kCFStringEncodingUTF8);
        }
        if (gUdid[0] && CFEqual(key, CFSTR("IOPlatformUUID"))) {
            DPLog(@"[DeviceProfile] IOKit(IOPlatformUUID) -> ПІДМІНЕНО");
            return CFStringCreateWithCString(kCFAllocatorDefault, gUdid, kCFStringEncodingUTF8);
        }
    }
    return orig_IORegistryEntryCreateCFProperty(entry, key, allocator, options);
}

// MobileGestalt
static CFTypeRef spoofedGestalt(CFStringRef key) {
    if (!key) return NULL;
    const char *value = NULL;
    if (CFEqual(key, CFSTR("ProductType"))) value = gModel;
    else if (CFEqual(key, CFSTR("HWModelStr"))) value = gBoard;
    else if (CFEqual(key, CFSTR("ProductVersion"))) value = gVersion;
    else if (CFEqual(key, CFSTR("BuildVersion"))) value = gBuild;
    else if (CFEqual(key, CFSTR("marketing-name"))) value = gName;
    else if (CFEqual(key, CFSTR("SerialNumber"))) value = gSerial;
    else if (CFEqual(key, CFSTR("UniqueDeviceID"))) value = gUdid;
    else if (CFEqual(key, CFSTR("InternationalMobileEquipmentIdentity"))) value = gImei;
    if (!value || !value[0]) return NULL;
    return CFStringCreateWithCString(kCFAllocatorDefault, value, kCFStringEncodingUTF8);
}

// ключі MobileGestalt, за якими ведеться лог — щоб не засмічувати файл
// сотнями інших, не пов'язаних з ідентифікацією пристрою, запитів
static NSSet<NSString *> *gLoggedGestaltKeys;

static CFTypeRef (*orig_MGCopyAnswer_internal)(CFStringRef, uint32_t *);

static CFTypeRef hooked_MGCopyAnswer_internal(CFStringRef key, uint32_t *type) {
    CFTypeRef fake = spoofedGestalt(key);
    if (key) {
        NSString *keyStr = (__bridge NSString *)key;
        if ([gLoggedGestaltKeys containsObject:keyStr]) {
            DPLog(@"[DeviceProfile] MobileGestalt(%@) -> %@", keyStr,
                  fake ? @"ПІДМІНЕНО" : @"оригінал (не підмінюється)");
        }
    }
    return fake ?: orig_MGCopyAnswer_internal(key, type);
}

// MGCopyAnswer складається з двох інструкцій, тому хукаємо функцію, на яку вона переходить
static void hookMobileGestalt(void) {
    void *lib = dlopen("/usr/lib/libMobileGestalt.dylib", RTLD_NOW);
    void *symbol = lib ? dlsym(lib, "MGCopyAnswer") : NULL;
    if (!symbol) return;
#if __has_feature(ptrauth_calls)
    symbol = ptrauth_strip(symbol, ptrauth_key_function_pointer);
#endif
    const uint32_t *code = (const uint32_t *)symbol;
    if (code[0] != 0xd2800001 || (code[1] & 0xfc000000) != 0x14000000) {
        NSLog(@"[DeviceProfile] MGCopyAnswer має невідомий вигляд, пропущено");
        return;
    }
    int32_t offset = (int32_t)(code[1] << 6) >> 6; // знакове 26-бітне зміщення
    void *target = (void *)(code + 1 + offset);
#if __has_feature(ptrauth_calls)
    target = ptrauth_sign_unauthenticated(target, ptrauth_key_function_pointer, 0);
#endif
    MSHookFunction(target, (void *)hooked_MGCopyAnswer_internal, (void **)&orig_MGCopyAnswer_internal);
}

// getifaddrs: так читають MAC-адресу мережевих інтерфейсів (en0 тощо)
static int (*orig_getifaddrs)(struct ifaddrs **);

static int hooked_getifaddrs(struct ifaddrs **ifap) {
    int result = orig_getifaddrs(ifap);
    if (result == 0 && ifap && gMacValid) {
        for (struct ifaddrs *ifa = *ifap; ifa; ifa = ifa->ifa_next) {
            if (ifa->ifa_addr && ifa->ifa_addr->sa_family == AF_LINK) {
                struct sockaddr_dl *sdl = (struct sockaddr_dl *)ifa->ifa_addr;
                if (sdl->sdl_alen == 6) {
                    memcpy(LLADDR(sdl), gMacBytes, 6);
                    DPLog(@"[DeviceProfile] getifaddrs(%s) MAC -> ПІДМІНЕНО", ifa->ifa_name ?: "?");
                }
            }
        }
    }
    return result;
}

// SystemVersion.plist
static CFDictionaryRef (*orig_CFCopySystemVersionDictionary)(void);

static NSDictionary *spoofedSystemVersion(NSDictionary *original) {
    if (!original) return original;
    NSMutableDictionary *result = [original mutableCopy];
    if (gVersion[0]) result[@"ProductVersion"] = @(gVersion);
    if (gBuild[0]) result[@"ProductBuildVersion"] = @(gBuild);
    return result;
}

static CFDictionaryRef hooked_CFCopySystemVersionDictionary(void) {
    CFDictionaryRef original = orig_CFCopySystemVersionDictionary();
    if (!original) return original;
    NSDictionary *result = spoofedSystemVersion((__bridge_transfer NSDictionary *)original);
    return (__bridge_retained CFDictionaryRef)result;
}

%hook NSDictionary

+ (NSDictionary *)dictionaryWithContentsOfFile:(NSString *)path {
    NSDictionary *result = %orig;
    return [path hasSuffix:@"/CoreServices/SystemVersion.plist"] ? spoofedSystemVersion(result) : result;
}

+ (NSDictionary *)dictionaryWithContentsOfURL:(NSURL *)url {
    NSDictionary *result = %orig;
    return [url.path hasSuffix:@"/CoreServices/SystemVersion.plist"] ? spoofedSystemVersion(result) : result;
}

%end

// User-Agent вбудованих вебсторінок
%hook WKWebView

- (instancetype)initWithFrame:(CGRect)frame configuration:(WKWebViewConfiguration *)configuration {
    WKWebView *view = %orig;
    if (view && gVersion[0]) {
        NSString *version = [@(gVersion) stringByReplacingOccurrencesOfString:@"." withString:@"_"];
        view.customUserAgent = [NSString stringWithFormat:
            @"Mozilla/5.0 (iPhone; CPU iPhone OS %@ like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148", version];
    }
    return view;
}

%end

%hook UIDevice

- (NSString *)model {
    return [ProfileManager sharedManager].isSpoofing ? @"iPhone" : %orig;
}

- (NSString *)systemVersion {
    ProfileManager *manager = [ProfileManager sharedManager];
    if (manager.isSpoofing && manager.selectedVersion.length) {
        return manager.selectedVersion;
    }
    return %orig;
}

- (NSString *)name {
    return [ProfileManager sharedManager].isSpoofing ? @"iPhone" : %orig;
}

- (NSUUID *)identifierForVendor {
    if ([ProfileManager sharedManager].isSpoofing && gIdfvString.length) {
        NSUUID *fake = [[NSUUID alloc] initWithUUIDString:gIdfvString];
        if (fake) {
            DPLog(@"[DeviceProfile] identifierForVendor -> ПІДМІНЕНО");
            return fake;
        }
    }
    DPLog(@"[DeviceProfile] identifierForVendor -> оригінал (не підмінюється)");
    return %orig;
}

%end

%hook NSProcessInfo

- (NSString *)operatingSystemVersionString {
    ProfileManager *manager = [ProfileManager sharedManager];
    if (manager.isSpoofing && manager.selectedVersion.length && manager.selectedBuild.length) {
        return [NSString stringWithFormat:@"Version %@ (Build %@)",
                manager.selectedVersion, manager.selectedBuild];
    }
    return %orig;
}

- (BOOL)isOperatingSystemAtLeastVersion:(NSOperatingSystemVersion)required {
    NSOperatingSystemVersion v = [self operatingSystemVersion];
    if (v.majorVersion != required.majorVersion) return v.majorVersion > required.majorVersion;
    if (v.minorVersion != required.minorVersion) return v.minorVersion > required.minorVersion;
    return v.patchVersion >= required.patchVersion;
}

- (NSOperatingSystemVersion)operatingSystemVersion {
    ProfileManager *manager = [ProfileManager sharedManager];
    if (manager.isSpoofing && manager.selectedVersion.length) {
        NSArray<NSString *> *p = [manager.selectedVersion componentsSeparatedByString:@"."];
        NSOperatingSystemVersion v = {
            p[0].integerValue,
            p.count > 1 ? p[1].integerValue : 0,
            p.count > 2 ? p[2].integerValue : 0
        };
        return v;
    }
    return %orig;
}

%end

%ctor {
    @autoreleasepool {
        // працюємо лише в програмах, вибраних у Параметрах
        NSString *bundleID = [NSBundle mainBundle].bundleIdentifier;
        if (!bundleID) return;

        ProfileManager *manager = [ProfileManager sharedManager];
        if (![manager.selectedApps containsObject:bundleID]) return;
        if (!manager.isSpoofing) {
            DPLog(@"[DeviceProfile] %@: спуфінг вимкнено", bundleID);
            return;
        }

        strlcpy(gModel, manager.selectedModel.UTF8String ?: "", sizeof(gModel));
        strlcpy(gBoard, manager.selectedBoard.UTF8String ?: "", sizeof(gBoard));
        strlcpy(gVersion, manager.selectedVersion.UTF8String ?: "", sizeof(gVersion));
        strlcpy(gBuild, manager.selectedBuild.UTF8String ?: "", sizeof(gBuild));

        // iOS 17.x це Darwin 23.x, iOS 18.x це Darwin 24.x
        NSArray<NSString *> *parts = [manager.selectedVersion componentsSeparatedByString:@"."];
        if (parts.count > 1) {
            snprintf(gRelease, sizeof(gRelease), "%d.%d.0", parts[0].intValue + 6, parts[1].intValue);
        }
        strlcpy(gName, [ProfileManager modelNames][manager.selectedModel].UTF8String ?: "", sizeof(gName));

        // ідентифікатори — підмінюються лише ті поля, що не залишені порожніми
        strlcpy(gSerial, manager.serialNumber.UTF8String ?: "", sizeof(gSerial));
        strlcpy(gUdid, manager.udid.UTF8String ?: "", sizeof(gUdid));
        strlcpy(gImei, manager.imei.UTF8String ?: "", sizeof(gImei));
        gIdfvString = manager.idfv.length ? [manager.idfv copy] : nil;

        gMacValid = NO;
        if (manager.macAddress.length) {
            NSArray<NSString *> *octets = [manager.macAddress componentsSeparatedByString:@":"];
            if (octets.count == 6) {
                uint8_t parsed[6];
                BOOL ok = YES;
                for (int i = 0; i < 6; i++) {
                    unsigned value = 0;
                    if (![[NSScanner scannerWithString:octets[i]] scanHexInt:&value]) { ok = NO; break; }
                    parsed[i] = (uint8_t)value;
                }
                if (ok) {
                    memcpy(gMacBytes, parsed, 6);
                    gMacValid = YES;
                }
            }
        }

        gLoggedGestaltKeys = [NSSet setWithArray:@[
            @"ProductType", @"HWModelStr", @"ProductVersion", @"BuildVersion", @"marketing-name",
            @"SerialNumber", @"UniqueDeviceID", @"InternationalMobileEquipmentIdentity"
        ]];

        hookMobileGestalt();
        void *versionSymbol = dlsym(RTLD_DEFAULT, "_CFCopySystemVersionDictionary");
        if (versionSymbol) {
            MSHookFunction(versionSymbol, (void *)hooked_CFCopySystemVersionDictionary,
                           (void **)&orig_CFCopySystemVersionDictionary);
        }

        MSHookFunction((void *)sysctlbyname, (void *)hooked_sysctlbyname, (void **)&orig_sysctlbyname);
        MSHookFunction((void *)sysctl, (void *)hooked_sysctl, (void **)&orig_sysctl);
        MSHookFunction((void *)uname, (void *)hooked_uname, (void **)&orig_uname);
        MSHookFunction((void *)IORegistryEntryCreateCFProperty,
                       (void *)hooked_IORegistryEntryCreateCFProperty,
                       (void **)&orig_IORegistryEntryCreateCFProperty);
        MSHookFunction((void *)getifaddrs, (void *)hooked_getifaddrs, (void **)&orig_getifaddrs);
        %init;

        DPLog(@"[DeviceProfile] активний у %@: модель=%s, iOS %s (%s)", bundleID, gModel, gVersion, gBuild);
        DPLog(@"[DeviceProfile] ідентифікатори: серійний=%s, UDID=%s, IDFV=%@, IMEI=%s, MAC=%s",
              gSerial[0] ? "задано" : "не підмінюється",
              gUdid[0] ? "задано" : "не підмінюється",
              gIdfvString.length ? @"задано" : @"не підмінюється",
              gImei[0] ? "задано" : "не підмінюється",
              gMacValid ? "задано" : "не підмінюється");
    }
}
