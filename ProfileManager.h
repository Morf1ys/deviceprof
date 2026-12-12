#import <Foundation/Foundation.h>

@interface ProfileManager : NSObject

@property (nonatomic, copy) NSString *selectedModel;
@property (nonatomic, copy) NSString *selectedVersion;
@property (nonatomic, readonly) NSString *selectedBoard;
@property (nonatomic, readonly) NSString *selectedBuild;
@property (nonatomic, assign) BOOL isSpoofing;
@property (nonatomic, copy) NSArray<NSString *> *selectedApps;

+ (instancetype)sharedManager;
+ (NSDictionary<NSString *, NSString *> *)modelBoards;
+ (NSDictionary<NSString *, NSString *> *)modelNames;
+ (NSDictionary<NSString *, NSString *> *)versionBuilds;

- (void)loadProfile;
- (void)saveProfile;
- (void)resetToDefaults;

@end