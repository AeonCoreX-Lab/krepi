#![cfg(target_os = "android")]
use i_slint_backend_android_activity::stylus;
use std::time::Duration;

slint::include_modules!();

#[unsafe(no_mangle)]
fn android_main(app: slint::android::AndroidApp) {
    slint::android::init(app).expect("slint android init");
    let window = MainWindow::new().expect("create window");
    let weak = window.as_weak();
    let timer = slint::Timer::default();
    timer.start(slint::TimerMode::Repeated, Duration::from_millis(50), move || {
        if let (Some(w), Some(s)) = (weak.upgrade(), stylus::latest()) {
            w.set_input_info(format!("{} p={:.2} tilt={:.2}", s.tool, s.pressure, s.tilt).into());
        }
    });
    window.run().expect("event loop");
}
