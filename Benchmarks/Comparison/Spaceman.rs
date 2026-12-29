//! Compiled in temporary checkouts only. Accepts a one-byte index into a fixed command table,
//! never a PID or an arbitrary command. The event loop follows the
//! agent's own host.rs (MIT, see Licenses/Spaceman.txt), so that it runs as it does in the full app.
#![allow(unsafe_code)]
#![allow(clippy::disallowed_methods, clippy::expect_used)]

use std::cell::{Cell, RefCell};
use std::io::{Read, Write};
use std::os::raw::c_void;
use std::ptr::NonNull;
use std::sync::{Arc, mpsc};
use std::time::Duration;

use block2::RcBlock;
use objc2::{MainThreadMarker, rc::Retained, rc::autoreleasepool};
use objc2_app_kit::{
    NSApplication, NSApplicationActivationPolicy, NSRunningApplication, NSWorkspace,
};
use objc2_core_foundation::{
    CFRetained, CFRunLoop, CFRunLoopSource, CFRunLoopSourceContext, kCFRunLoopCommonModes,
};
use objc2_foundation::{NSRunLoop, NSRunLoopCommonModes, NSTimer};
use spaceman::app::{HostCallbacks, MainThreadAgent, TICK_INTERVAL, comparison};

const CONFIG: &str = r#"version = 1
[settings]
layout = "columns"
hud = false
menu_bar_icon = "off"
trackpad_swipe = false
trackpad_swipe_suppress_scroll = false
[shortcuts]
option_click_keep_visible = false
"#;

thread_local! {
    static AGENT: RefCell<Option<MainThreadAgent>> = const { RefCell::new(None) };
    static TIMER: RefCell<Option<(Retained<NSTimer>, Duration)>> = const { RefCell::new(None) };
    static WAKE: RefCell<Option<CFRetained<CFRunLoopSource>>> = const { RefCell::new(None) };
    static REQUESTS: RefCell<Option<(mpsc::Receiver<u8>, comparison::Port)>> = const { RefCell::new(None) };
    static DEFERRED: Cell<bool> = const { Cell::new(false) };
}

fn parent() -> i32 {
    // SAFETY: `getppid` has no preconditions.
    unsafe { libc::getppid() }
}

fn check(started_by: i32) {
    let front = NSWorkspace::sharedWorkspace()
        .frontmostApplication()
        .map(|app| app.processIdentifier());
    if parent() != started_by || front != Some(started_by) {
        std::process::exit(78);
    }
}

fn signal(source: &CFRunLoopSource) {
    source.signal();
    if let Some(main) = CFRunLoop::main() {
        main.wake_up();
    }
}

fn pump(fast: bool) {
    AGENT.with(|slot| {
        let Ok(mut slot) = slot.try_borrow_mut() else {
            DEFERRED.with(|deferred| deferred.set(fast));
            return;
        };
        let Some(agent) = slot.as_mut() else { return };
        if fast {
            REQUESTS.with(|slot| {
                if let Some((requests, port)) = slot.borrow().as_ref() {
                    while let Ok(index) = requests.try_recv() {
                        check(parent());
                        if !port.send(usize::from(index)) {
                            std::process::exit(82);
                        }
                    }
                }
            });
            agent.drain_fast_actions();
        } else {
            // The driver ends a session with SIGTERM, which the agent reports here.
            if !matches!(agent.tick(), spaceman::app::TickOutcome::Continue) {
                std::process::exit(0);
            }
        }
        TIMER.with(|slot| {
            if let Some((timer, tolerance)) = slot.borrow_mut().as_mut()
                && *tolerance != agent.timer_tolerance()
            {
                *tolerance = agent.timer_tolerance();
                timer.setTolerance(tolerance.as_secs_f64());
            }
        });
    });
    if DEFERRED.with(|deferred| deferred.replace(false)) {
        WAKE.with(|slot| slot.borrow().as_ref().map(|source| signal(source)));
    }
}

unsafe extern "C-unwind" fn perform(_info: *mut c_void) {
    autoreleasepool(|_| pump(true));
}

struct Shared(CFRetained<CFRunLoopSource>);
// SAFETY: `CFRunLoopSourceSignal` and `CFRunLoopWakeUp` may be called from any thread.
unsafe impl Send for Shared {}
// SAFETY: See above. Nothing else on the source is used away from the main thread.
unsafe impl Sync for Shared {}
impl Shared {
    fn signal(&self) {
        signal(&self.0);
    }
}

fn main() {
    let pid = parent();
    let mode = std::env::var("BENCH_CASE").unwrap_or_default();
    let allowed = NSRunningApplication::runningApplicationWithProcessIdentifier(pid).is_some_and(
        |app| {
            app.bundleIdentifier()
                .is_some_and(|id| id.to_string() == "app.rektile.benchmark.fixture")
                && app.activationPolicy() == NSApplicationActivationPolicy::Accessory
        },
    );
    if !allowed
        || !spaceman::macos::accessibility_trusted()
        || !matches!(mode.as_str(), "split" | "workspace")
    {
        std::process::exit(77);
    }
    check(pid);
    let marker = MainThreadMarker::new().expect("main thread");
    let app = NSApplication::sharedApplication(marker);
    app.setActivationPolicy(NSApplicationActivationPolicy::Accessory);

    let mut context = CFRunLoopSourceContext {
        version: 0,
        info: std::ptr::null_mut(),
        retain: None,
        release: None,
        copyDescription: None,
        equal: None,
        hash: None,
        schedule: None,
        cancel: None,
        perform: Some(perform),
    };
    // SAFETY: The context is a valid version 0 context and is copied during creation.
    let source =
        unsafe { CFRunLoopSource::new(None, 0, &raw mut context) }.expect("run loop source");
    // SAFETY: The mode is a static Core Foundation constant.
    CFRunLoop::main()
        .expect("main run loop")
        .add_source(Some(&source), unsafe { kCFRunLoopCommonModes });
    WAKE.with(|slot| *slot.borrow_mut() = Some(source.clone()));
    let shared = Arc::new(Shared(source));

    // Same layout as the other hosts: columns, no gaps, nothing drawn on top. The driver points
    // HOME at a new folder for every session.
    let config = spaceman::config::config_path().expect("config path");
    std::fs::create_dir_all(config.parent().expect("support folder")).expect("support folder");
    std::fs::write(&config, CONFIG).expect("config");
    let (prepared, _bridge) = spaceman::app::prepare().expect("prepare");
    let port = comparison::Port::new(&prepared, &mode);
    let wake = Arc::clone(&shared);
    let callbacks = HostCallbacks {
        open_settings: Box::new(|| Ok(())),
        open_target: Box::new(|_| Ok(())),
        open_setup: Box::new(|| Ok(())),
        open_arrange: Box::new(|| Ok(())),
        save_hud: Box::new(|_| Ok(())),
        wake_main_loop: Arc::new(move || wake.signal()),
    };
    let agent = prepared
        .start_main_thread(callbacks, false)
        .expect("start");
    let tolerance = agent.timer_tolerance();
    AGENT.with(|slot| *slot.borrow_mut() = Some(agent));
    let block = RcBlock::new(|_: NonNull<NSTimer>| autoreleasepool(|_| pump(false)));
    // SAFETY: Scheduled on the main run loop. The block touches only main-thread state.
    let timer = unsafe {
        NSTimer::scheduledTimerWithTimeInterval_repeats_block(
            TICK_INTERVAL.as_secs_f64(),
            true,
            &block,
        )
    };
    timer.setTolerance(tolerance.as_secs_f64());
    // SAFETY: Both the main run loop and the mode constant are valid on this thread.
    unsafe { NSRunLoop::mainRunLoop().addTimer_forMode(&timer, NSRunLoopCommonModes) };
    TIMER.with(|slot| *slot.borrow_mut() = Some((timer, tolerance)));

    let (send, requests) = mpsc::channel();
    REQUESTS.with(|slot| *slot.borrow_mut() = Some((requests, port)));
    std::thread::spawn(move || {
        let mut byte = [0_u8; 1];
        while std::io::stdin().read_exact(&mut byte).is_ok() && byte[0] != 255 {
            if send.send(byte[0]).is_err() {
                break;
            }
            shared.signal();
        }
        std::process::exit(0);
    });
    let mut out = std::io::stdout();
    out.write_all(b"READY\n")
        .and_then(|()| out.flush())
        .expect("driver");
    app.run();
}
