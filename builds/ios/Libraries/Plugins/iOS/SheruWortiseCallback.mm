#import <Foundation/Foundation.h>

extern void UnitySendMessage(const char *obj, const char *method, const char *msg);

extern "C" void Sheru_Wortise_SendMessage(const char *obj, const char *method, const char *msg) {
    if (!obj || !method) return;
    UnitySendMessage(obj, method, msg ? msg : "");
}
