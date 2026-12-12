#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <sys/sysctl.h>
#import <mach/mach.h>
#import <IOKit/IOKitLib.h>
#import <substrate.h>
#import <errno.h>
#import "ProfileManager.h"

static int writeSysctlString(NSString *value, void *oldp, size_t *oldlenp) {
    const char *str = value.UTF8String;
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
    ProfileManager *manager = [ProfileManager sharedManager];

    if (manager.isSpoofing && name && !newp) {
        if (strcmp(name, "hw.machine") == 0 && manager.selectedModel.length) {
            return writeSysctlString(manager.selectedModel, oldp, oldlenp);
        }
        if (strcmp(name, "hw.model") == 0 && manager.selectedBoard.length) {
            return writeSysctlString(manager.selectedBoard, oldp, oldlenp);
        }
    }
    return orig_sysctlbyname(name, oldp, oldlenp, newp, newlen);
}

// IOKit
static CFTypeRef (*orig_IORegistryEntryCreateCFProperty)(io_registry_entry_t, CFStringRef, CFAllocatorRef, IOOptionBits);

static CFTypeRef hooked_IORegistryEntryCreateCFProperty(io_registry_entry_t entry, CFStringRef key, CFAllocatorRef allocator, IOOptionBits options) {
    ProfileManager *manager = [ProfileManager sharedManager];

    if (manager.isSpoofing && key && manager.selectedModel.length &&
        CFEqual(key, CFSTR("model")) &&
        IOObjectConformsTo(entry, "IOPlatformExpertDevice")) {
        const char *str = manager.selectedModel.UTF8String;
        return CFDataCreate(allocator, (const UInt8 *)str, strlen(str) + 1);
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
        // менеджер треба створити до встановлення хуків
        ProfileManager *manager = [ProfileManager sharedManager];

        // працюємо лише в програмах, вибраних у Параметрах
        NSString *bundleID = [NSBundle mainBundle].bundleIdentifier;
        if (!bundleID || ![manager.selectedApps containsObject:bundleID]) return;

        MSHookFunction((void *)sysctlbyname,
                       (void *)hooked_sysctlbyname,
                       (void **)&orig_sysctlbyname);
        MSHookFunction((void *)IORegistryEntryCreateCFProperty,
                       (void *)hooked_IORegistryEntryCreateCFProperty,
                       (void **)&orig_IORegistryEntryCreateCFProperty);
        %init;
    }
}