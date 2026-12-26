// 游龙安全护盾 - 块设备只读绑定工具
// 把传入的设备节点 bind 到自身并 remount 成只读，内核 VFS 会拒绝一切写打开（EROFS）。
use std::ffi::CString;
use std::os::raw::{c_char, c_ulong, c_void};
use std::process::exit;

extern "C" {
    fn mount(
        source: *const c_char,
        target: *const c_char,
        fstype: *const c_char,
        flags: c_ulong,
        data: *const c_void,
    ) -> i32;
}

const MS_RDONLY: c_ulong = 1;
const MS_REMOUNT: c_ulong = 32;
const MS_BIND: c_ulong = 4096;

fn main() {
    let args: Vec<String> = std::env::args().collect();
    if args.len() < 2 {
        eprintln!("usage: roblock <device>...");
        exit(2);
    }
    let mut fail = 0;
    for p in &args[1..] {
        let c = match CString::new(p.as_bytes()) {
            Ok(c) => c,
            Err(_) => {
                fail += 1;
                continue;
            }
        };
        unsafe {
            if mount(c.as_ptr(), c.as_ptr(), std::ptr::null(), MS_BIND, std::ptr::null()) != 0 {
                eprintln!("bind {} failed", p);
                fail += 1;
                continue;
            }
            if mount(
                std::ptr::null(),
                c.as_ptr(),
                std::ptr::null(),
                MS_REMOUNT | MS_BIND | MS_RDONLY,
                std::ptr::null(),
            ) != 0
            {
                eprintln!("remount ro {} failed", p);
                fail += 1;
            }
        }
    }
    exit(if fail == 0 { 0 } else { 1 });
}
