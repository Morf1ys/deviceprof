#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <sys/sysctl.h>
#import <sys/utsname.h>
#import <mach/mach.h>
#import <IOKit/IOKitLib.h>
#import <substrate.h>
#import <errno.h>
#import <string.h>
#import "ProfileManager.h"

// значення кешуються один раз у %ctor, щоб у C-хуках не викликати Objective-C
static char gModel[32];
static char gBoard[32];
static char gVersion[16];
static char gBuild[16];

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
        if (strcmp(name, "hw.machine") == 0 || strcmp(name, "hw.product") == 0) value = gModel;
        else if (strcmp(name, "hw.model") == 0) value = gBoard;
        else if (strcmp(name, "kern.osproductversion") == 0) value = gVersion;
        else if (strcmp(name, "kern.osversion") == 0) value = gBuild;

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
    }
    return result;
}

// IOKit
static CFTypeRef (*orig_IORegistryEntryCreateCFProperty)(io_registry_entry_t, CFStringRef, CFAllocatorRef, IOOptionBits);

static CFTypeRef hooked_IORegistryEntryCreateCFProperty(io_registry_entry_t entry, CFStringRef key, CFAllocatorRef allocator, IOOptionBits options) {
    if (key && gModel[0] && CFEqual(key, CFSTR("model")) &&
        IOObjectConformsTo(entry, "IOPlatformExpertDevice")) {
        return CFDataCreate(allocator, (const UInt8 *)gModel, strlen(gModel) + 1);
    }
    return orig_IORegistryEntryCreateCFProperty(entry, key, allocator, options);
}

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
            NSLog(@"[DeviceProfile] %@: спуфінг вимкнено", bundleID);
            return;
        }

        strlcpy(gModel, manager.selectedModel.UTF8String ?: "", sizeof(gModel));
        strlcpy(gBoard, manager.selectedBoard.UTF8String ?: "", sizeof(gBoard));
        strlcpy(gVersion, manager.selectedVersion.UTF8String ?: "", sizeof(gVersion));
        strlcpy(gBuild, manager.selectedBuild.UTF8String ?: "", sizeof(gBuild));

        MSHookFunction((void *)sysctlbyname, (void *)hooked_sysctlbyname, (void **)&orig_sysctlbyname);
        MSHookFunction((void *)sysctl, (void *)hooked_sysctl, (void **)&orig_sysctl);
        MSHookFunction((void *)uname, (void *)hooked_uname, (void **)&orig_uname);
        MSHookFunction((void *)IORegistryEntryCreateCFProperty,
                       (void *)hooked_IORegistryEntryCreateCFProperty,
                       (void **)&orig_IORegistryEntryCreateCFProperty);
        %init;

        NSLog(@"[DeviceProfile] активний у %@: %s, iOS %s (%s)", bundleID, gModel, gVersion, gBuild);
    }
}
