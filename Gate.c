#include <Security/Security.h>
#include <unistd.h>
#include <stdbool.h>

// Check the live process, not just the plist supplied at build time.
// An unsupported OS or a build missing its sandbox must not read anything.
extern int sandbox_check(pid_t, const char *, int, ...) __attribute__((weak_import));
static bool flag(SecTaskRef task, CFStringRef key) {
    CFTypeRef value=SecTaskCopyValueForEntitlement(task,key,NULL);
    bool enabled=value && CFEqual(value,kCFBooleanTrue);
    if(value) CFRelease(value);
    return enabled;
}
int island_offline_gate(void) {
    if(!sandbox_check) return 0;
    SecTaskRef task=SecTaskCreateFromSelf(NULL);
    if(!task) return 0;
    bool valid=flag(task,CFSTR("com.apple.security.app-sandbox")) &&
        !flag(task,CFSTR("com.apple.security.network.client")) &&
        !flag(task,CFSTR("com.apple.security.network.server"));
    CFRelease(task);
    return valid && sandbox_check(getpid(),"network-outbound",0)==1 &&
        sandbox_check(getpid(),"network-inbound",0)==1;
}
