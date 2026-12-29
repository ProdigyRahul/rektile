// Compiled in temporary checkouts only, at the end of the agent's own input.m. The agent runs
// unchanged. Its shortcuts are kept here instead of being registered with macOS, and a one-byte
// index into a fixed table delivers one of them the way its Carbon handler does.
#undef CGWindowListCopyWindowInfo

static pid_t bench_parent;
static int32_t bench_pids[16];
static size_t bench_pid_count;
static struct { UInt32 key, id; } bench_keys[16];
static size_t bench_key_count;

// Keys 1 to 7 of the settings below.
static const UInt32 bench_codes[] = {0x12, 0x13, 0x14, 0x15, 0x17, 0x16, 0x1A};
static const char *bench_split = "\"cmd+ctrl+alt+shift+1\" = \"layout\"\n";
static const char *bench_workspace =
    "\"cmd+ctrl+alt+shift+1\" = \"move 2\"\n"
    "\"cmd+ctrl+alt+shift+2\" = \"switch 2\"\n"
    "\"cmd+ctrl+alt+shift+3\" = \"move 1 --follow\"\n"
    "\"cmd+ctrl+alt+shift+4\" = \"move 2 --follow\"\n"
    "\"cmd+ctrl+alt+shift+5\" = \"back-and-forth\"\n";
// The keys that the driver's actions press, in its order.
static const uint8_t bench_presses[] = {0, 1, 2, 3, 4, 4, 2};

static bool bench_is_workspace(void) {
    return strcmp(getenv("BENCH_CASE") ?: "", "workspace") == 0;
}

static bool bench_allowed(int32_t pid) {
    for (size_t i = 0; i < bench_pid_count; i++) {
        if (bench_pids[i] == pid) { return true; }
    }
    return false;
}

// Every window and application list keeps only the fixture's processes.
CFArrayRef bench_windows(CGWindowListOption option, CGWindowID relative) {
    CFArrayRef all = CGWindowListCopyWindowInfo(option, relative);
    if (all == NULL) { return NULL; }
    CFMutableArrayRef own = CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks);
    for (CFIndex i = 0; i < CFArrayGetCount(all); i++) {
        CFDictionaryRef window = CFArrayGetValueAtIndex(all, i);
        int32_t pid = 0;
        CFNumberRef owner = CFDictionaryGetValue(window, kCGWindowOwnerPID);
        if (owner != NULL && CFNumberGetValue(owner, kCFNumberSInt32Type, &pid) && bench_allowed(pid)) {
            CFArrayAppendValue(own, window);
        }
    }
    CFRelease(all);
    return own;
}

NSArray<NSRunningApplication *> *bench_apps(void) {
    NSMutableArray *apps = [NSMutableArray array];
    for (size_t i = 0; i < bench_pid_count; i++) {
        NSRunningApplication *app = [NSRunningApplication runningApplicationWithProcessIdentifier:bench_pids[i]];
        if (app != nil) { [apps addObject:app]; }
    }
    return apps;
}

static void bench_press(uint8_t index) {
    pid_t front = NSWorkspace.sharedWorkspace.frontmostApplication.processIdentifier;
    if (getppid() != bench_parent || front != bench_parent) { exit(78); }
    if (index >= (bench_is_workspace() ? sizeof(bench_presses) : 2)) { exit(82); }
    UInt32 key = bench_codes[bench_is_workspace() ? bench_presses[index] : 0];
    for (size_t i = 0; i < bench_key_count; i++) {
        if (bench_keys[i].key != key) { continue; }
        uint8_t payload[4];
        sm_put_u32_le(payload, bench_keys[i].id);
        (void)sm_event_push(SM_EVENT_HOTKEY, 0, payload, (uint32_t)sizeof(payload), true);
        return;
    }
    exit(82);
}

static void *bench_listen(void *unused) {
    (void)unused;
    uint8_t byte = 0;
    if (write(STDOUT_FILENO, "READY\n", 6) != 6) { exit(79); }
    while (read(STDIN_FILENO, &byte, 1) == 1 && byte != 255) {
        uint8_t index = byte;
        dispatch_async(dispatch_get_main_queue(), ^{ bench_press(index); });
    }
    exit(0);
}

OSStatus bench_register(
    UInt32 key, UInt32 modifiers, EventHotKeyID hotkey, EventTargetRef target, OptionBits options,
    EventHotKeyRef *out
) {
    (void)modifiers; (void)target; (void)options;
    static bool listening = false;
    if (hotkey.id == 0) { bench_key_count = 0; }
    if (bench_key_count == 16) { exit(82); }
    bench_keys[bench_key_count].key = key;
    bench_keys[bench_key_count++].id = hotkey.id;
    *out = (EventHotKeyRef)&bench_keys;
    if (!listening && bench_key_count == (bench_is_workspace() ? 5 : 1)) {
        listening = true;
        pthread_t thread;
        if (pthread_create(&thread, NULL, bench_listen, NULL) != 0) { exit(79); }
        pthread_detach(thread);
    }
    return noErr;
}

__attribute__((constructor)) static void bench_start(void) {
    @autoreleasepool {
        bench_parent = getppid();
        NSRunningApplication *parent = [NSRunningApplication runningApplicationWithProcessIdentifier:bench_parent];
        NSString *mode = NSProcessInfo.processInfo.environment[@"BENCH_CASE"];
        if (![parent.bundleIdentifier isEqual:@"app.rektile.benchmark.fixture"]
            || parent.activationPolicy != NSApplicationActivationPolicyAccessory || !AXIsProcessTrusted()
            || ![@[@"split", @"apps", @"workspace"] containsObject:mode ?: @""]) {
            exit(77);
        }
        bench_pids[bench_pid_count++] = bench_parent;
        NSString *helpers = NSProcessInfo.processInfo.environment[@"BENCH_PIDS"] ?: @"";
        for (NSString *pid in [helpers componentsSeparatedByString:@","]) {
            if (pid.intValue > 0 && bench_pid_count < 16) { bench_pids[bench_pid_count++] = pid.intValue; }
        }
        // Same layout as the other hosts: columns, no gaps, nothing drawn on top. The driver
        // points HOME at a new folder for every session.
        NSString *home = NSProcessInfo.processInfo.environment[@"HOME"];
        if (![home containsString:@"rektile-compare."]) { exit(77); }
        NSString *config = [home stringByAppendingPathComponent:@"config.toml"];
        NSString *text = [NSString stringWithFormat:
            @"version = 1\n[settings]\nlayout = \"columns\"\nhud = false\nmenu_bar_icon = \"off\"\n"
             "trackpad_swipe = false\ntrackpad_swipe_suppress_scroll = false\n[shortcuts]\ndefaults = false\n"
             "option_click_keep_visible = false\n[shortcuts.bindings]\n%s",
            bench_is_workspace() ? bench_workspace : bench_split];
        if (![text writeToFile:config atomically:YES encoding:NSUTF8StringEncoding error:NULL]) { exit(79); }
        setenv("SPACEMAN_CONFIG", config.UTF8String, 1);
        setenv("SPACEMAN_APPLICATION_SUPPORT", [home stringByAppendingPathComponent:@"support"].UTF8String, 1);
        setenv("SPACEMAN_DISABLE_UPDATES", "1", 1);
    }
}
