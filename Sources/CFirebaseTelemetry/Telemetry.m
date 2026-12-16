#import "CFirebaseTelemetry.h"

// iOS 15 branch: Firebase Analytics/Crashlytics are disabled. This fork must not
// send the user's usage or crash data to the upstream project's Firebase, and
// dropping the SDK also removes its download/staging step from CI. The two C
// entry points keep their signatures so call sites stay unchanged; both no-op.
// See docs/ios15.md.
void LiLiteConfigureFirebase(void) {}
void LiLiteRecordTab(const char *name) { (void)name; }
