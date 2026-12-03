#import <UIKit/UIKit.h>

// MARK: NAGRAM — write the first checkpoint before UIKit initializes the main delegate.
extern int32_t wygram_startup_begin(void);

int main(int argc, char *argv[]) {
    @autoreleasepool {
        if (wygram_startup_begin()) {
            return UIApplicationMain(argc, argv, nil, @"WyGramStartupRecoveryDelegate");
        }
        return UIApplicationMain(argc, argv, @"Application", @"AppDelegate");
    }
}
