// MARK: NAGRAM — the recovery screen initializes UIKit without opening Telegram accounts.
#import <UIKit/UIKit.h>

extern char *wygram_startup_copy_report(void);
extern void wygram_startup_retry_next_launch(void);

@interface WyGramStartupRecoveryController : UIViewController
@property (nonatomic, copy) NSString *report;
@end

@implementation WyGramStartupRecoveryController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.systemBackgroundColor;
    char *report = wygram_startup_copy_report();
    self.report = report == NULL ? @"WyGram 启动记录暂不可用" : [NSString stringWithUTF8String:report];
    free(report);

    UILabel *title = [[UILabel alloc] init];
    title.text = @"WyGram 启动诊断";
    title.font = [UIFont preferredFontForTextStyle:UIFontTextStyleTitle1];
    title.adjustsFontForContentSizeCategory = YES;
    title.numberOfLines = 0;
    UILabel *explanation = [[UILabel alloc] init];
    explanation.text = @"上次启动未完成。请复制下面的信息，便于定位退出位置。";
    explanation.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    explanation.adjustsFontForContentSizeCategory = YES;
    explanation.numberOfLines = 0;
    UIButton *copy = [UIButton buttonWithType:UIButtonTypeSystem];
    [copy setTitle:@"复制诊断信息" forState:UIControlStateNormal];
    [copy addTarget:self action:@selector(copyReport) forControlEvents:UIControlEventTouchUpInside];
    UIButton *retry = [UIButton buttonWithType:UIButtonTypeSystem];
    [retry setTitle:@"下次启动重试" forState:UIControlStateNormal];
    [retry addTarget:self action:@selector(retry) forControlEvents:UIControlEventTouchUpInside];
    UIStackView *header = [[UIStackView alloc] initWithArrangedSubviews:@[title, explanation, copy, retry]];
    header.axis = UILayoutConstraintAxisVertical;
    header.spacing = 12;
    header.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:header];

    UITextView *details = [[UITextView alloc] init];
    details.text = self.report;
    details.editable = NO;
    details.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    details.adjustsFontForContentSizeCategory = YES;
    details.backgroundColor = UIColor.secondarySystemBackgroundColor;
    details.layer.cornerRadius = 12;
    details.textContainerInset = UIEdgeInsetsMake(12, 12, 12, 12);
    details.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:details];
    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [header.topAnchor constraintEqualToAnchor:safe.topAnchor constant:24],
        [header.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:24],
        [header.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-24],
        [details.topAnchor constraintEqualToAnchor:header.bottomAnchor constant:16],
        [details.leadingAnchor constraintEqualToAnchor:header.leadingAnchor],
        [details.trailingAnchor constraintEqualToAnchor:header.trailingAnchor],
        [details.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-24]
    ]];
}

- (void)copyReport {
    UIPasteboard.generalPasteboard.string = self.report;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"已复制" message:@"请将诊断信息发送给我。" preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)retry {
    wygram_startup_retry_next_launch();
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"已准备重试" message:@"请回到主屏幕，完整关闭 WyGram 后重新打开。" preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"好" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
@end

@interface WyGramStartupRecoveryDelegate : UIResponder <UIApplicationDelegate>
- (UIWindow *)startupRecoveryWindowForScene:(UIWindowScene *)scene;
@end

@implementation WyGramStartupRecoveryDelegate
- (UIWindow *)startupRecoveryWindowForScene:(UIWindowScene *)scene {
    UIWindow *window = [[UIWindow alloc] initWithWindowScene:scene];
    window.rootViewController = [[WyGramStartupRecoveryController alloc] init];
    [window makeKeyAndVisible];
    return window;
}

- (UISceneConfiguration *)application:(UIApplication *)application configurationForConnectingSceneSession:(UISceneSession *)session options:(UISceneConnectionOptions *)options {
    // Keep the existing delegate in persisted scene sessions for both launch modes.
    UISceneConfiguration *configuration = [[UISceneConfiguration alloc] initWithName:@"Nagram" sessionRole:session.role];
    if ([session.role isEqualToString:UIWindowSceneSessionRoleApplication]) {
        configuration.delegateClass = NSClassFromString(@"NagramSceneDelegate");
    }
    return configuration;
}
@end
