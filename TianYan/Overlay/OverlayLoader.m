//
//  OverlayLoader.m
//  天眼 TianYan · 越狱 / TrollStore 悬浮层
//
//  以 dylib / Tweak 形式注入 SpringBoard 或目标 App 时，进程启动即拉起悬浮层。
//  只有定义了 JAILBREAK_OVERLAY 宏才会编译出内容，普通 App 包不受影响。
//
//  by可乐
//

#if JAILBREAK_OVERLAY

#import <Foundation/Foundation.h>

__attribute__((constructor))
static void TianYanOverlayConstructor(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        Class launcherClass = NSClassFromString(@"TianYanOverlayLauncher");
        if (launcherClass == Nil) {
            NSLog(@"[天眼] 未找到 TianYanOverlayLauncher，悬浮层未挂载");
            return;
        }
        SEL selector = NSSelectorFromString(@"bootstrap");
        if (![launcherClass respondsToSelector:selector]) {
            NSLog(@"[天眼] OverlayLauncher 缺少 +bootstrap");
            return;
        }
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
        [launcherClass performSelector:selector];
#pragma clang diagnostic pop
    });
}

#endif
