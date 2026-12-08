#import <Foundation/Foundation.h>
#import <StoreKit/StoreKit.h>

extern void UnitySendMessage(const char *obj, const char *method, const char *msg);

@interface SheruStoreKitHandler : NSObject <SKProductsRequestDelegate, SKPaymentTransactionObserver>
@property (nonatomic, strong) SKProduct *vipWeeklyProduct;
@property (nonatomic, copy) NSString *targetProductId;
@property (nonatomic, copy) NSString *unityReceiver;
+ (instancetype)shared;
- (void)initializeWithProductId:(NSString *)productId receiver:(NSString *)receiver;
- (void)purchaseVipWeekly;
- (void)restorePurchases;
@end

@implementation SheruStoreKitHandler

+ (instancetype)shared {
    static SheruStoreKitHandler *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[SheruStoreKitHandler alloc] init];
    });
    return instance;
}

- (void)sendToUnity:(NSString *)method message:(NSString *)msg {
    if (self.unityReceiver.length == 0) return;
    UnitySendMessage([self.unityReceiver UTF8String],
                     [method UTF8String],
                     [(msg ?: @"") UTF8String]);
}

- (void)initializeWithProductId:(NSString *)productId receiver:(NSString *)receiver {
    self.targetProductId = productId;
    self.unityReceiver = receiver;
    [[SKPaymentQueue defaultQueue] removeTransactionObserver:self];
    [[SKPaymentQueue defaultQueue] addTransactionObserver:self];

    NSSet *ids = [NSSet setWithObject:productId];
    SKProductsRequest *req = [[SKProductsRequest alloc] initWithProductIdentifiers:ids];
    req.delegate = self;
    [req start];
}

- (void)productsRequest:(SKProductsRequest *)request didReceiveResponse:(SKProductsResponse *)response {
    for (SKProduct *prod in response.products) {
        if ([prod.productIdentifier isEqualToString:self.targetProductId]) {
            self.vipWeeklyProduct = prod;
            NSNumberFormatter *fmt = [[NSNumberFormatter alloc] init];
            fmt.numberStyle = NSNumberFormatterCurrencyStyle;
            fmt.locale = prod.priceLocale;
            NSString *priceStr = [fmt stringFromNumber:prod.price] ?: @"$19.99";
            [self sendToUnity:@"OnStoreKitPriceLoaded" message:priceStr];
            return;
        }
    }
    [self sendToUnity:@"OnStoreKitPriceLoaded" message:@"$19.99"];
}

- (void)request:(SKRequest *)request didFailWithError:(NSError *)error {
    [self sendToUnity:@"OnStoreKitPriceLoaded" message:@"$19.99"];
}

- (void)purchaseVipWeekly {
    if (![SKPaymentQueue canMakePayments]) {
        [self sendToUnity:@"OnStoreKitPurchaseFailed" message:@"Purchases are disabled on this device."];
        return;
    }
    if (self.vipWeeklyProduct != nil) {
        SKPayment *payment = [SKPayment paymentWithProduct:self.vipWeeklyProduct];
        [[SKPaymentQueue defaultQueue] addPayment:payment];
    } else if (self.targetProductId.length > 0) {
        // Re-request product and inform user if App Store metadata hasn't arrived yet
        NSSet *ids = [NSSet setWithObject:self.targetProductId];
        SKProductsRequest *req = [[SKProductsRequest alloc] initWithProductIdentifiers:ids];
        req.delegate = self;
        [req start];
        [self sendToUnity:@"OnStoreKitPurchaseFailed" message:@"Connecting to App Store... Please tap Subscribe again."];
    }
}

- (void)restorePurchases {
    [[SKPaymentQueue defaultQueue] restoreCompletedTransactions];
}

- (void)paymentQueue:(SKPaymentQueue *)queue updatedTransactions:(NSArray<SKPaymentTransaction *> *)transactions {
    for (SKPaymentTransaction *tx in transactions) {
        switch (tx.transactionState) {
            case SKPaymentTransactionStatePurchased:
            case SKPaymentTransactionStateRestored:
                if ([tx.payment.productIdentifier isEqualToString:self.targetProductId]) {
                    [self sendToUnity:@"OnStoreKitPurchaseSuccess" message:tx.payment.productIdentifier];
                }
                [[SKPaymentQueue defaultQueue] finishTransaction:tx];
                break;

            case SKPaymentTransactionStateFailed: {
                NSString *errMsg = tx.error.code == SKErrorPaymentCancelled
                    ? @"cancelled"
                    : (tx.error.localizedDescription ?: @"Purchase failed.");
                [self sendToUnity:@"OnStoreKitPurchaseFailed" message:errMsg];
                [[SKPaymentQueue defaultQueue] finishTransaction:tx];
                break;
            }

            case SKPaymentTransactionStateDeferred:
                [self sendToUnity:@"OnStoreKitPurchaseFailed" message:@"Purchase pending family approval."];
                break;

            default:
                break;
        }
    }
}

- (void)paymentQueueRestoreCompletedTransactionsFinished:(SKPaymentQueue *)queue {
    [self sendToUnity:@"OnStoreKitRestoreFinished" message:@"ok"];
}

- (void)paymentQueue:(SKPaymentQueue *)queue restoreCompletedTransactionsFailedWithError:(NSError *)error {
    [self sendToUnity:@"OnStoreKitPurchaseFailed" message:(error.localizedDescription ?: @"Restore failed.")];
}

@end

extern "C" {
    void Sheru_StoreKit_Initialize(const char *productId, const char *unityReceiver) {
        NSString *pid = productId ? [NSString stringWithUTF8String:productId] : @"sheru.game.vip.weekly";
        NSString *recv = unityReceiver ? [NSString stringWithUTF8String:unityReceiver] : @"[SheruBhai Rich Life Manager]";
        [[SheruStoreKitHandler shared] initializeWithProductId:pid receiver:recv];
    }

    void Sheru_StoreKit_PurchaseVipWeekly(void) {
        [[SheruStoreKitHandler shared] purchaseVipWeekly];
    }

    void Sheru_StoreKit_RestorePurchases(void) {
        [[SheruStoreKitHandler shared] restorePurchases];
    }
}
