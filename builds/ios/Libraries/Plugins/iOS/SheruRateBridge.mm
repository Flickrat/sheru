#import <StoreKit/StoreKit.h>
#import <UIKit/UIKit.h>

extern "C" {
    void Sheru_RequestNativeAppStoreReview(void) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (@available(iOS 14.0, *)) {
                UIWindowScene *activeScene = nil;
                for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
                    if (scene.activationState == UISceneActivationStateForegroundActive &&
                        [scene isKindOfClass:[UIWindowScene class]]) {
                        activeScene = (UIWindowScene *)scene;
                        break;
                    }
                }
                if (activeScene != nil) {
                    [SKStoreReviewController requestReviewInScene:activeScene];
                    return;
                }
            }
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
            [SKStoreReviewController requestReview];
#pragma clang diagnostic pop
        });
    }
}
