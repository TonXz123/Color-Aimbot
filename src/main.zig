const std = @import("std");
const win = std.os.windows;
const DxgiCapture = @import("dxgi_capture.zig").DxgiCapture;

// ========================================================== //
// ส่วนประกาศฟังก์ชัน Windows API ที่ต้องใช้
// ========================================================== //
extern "user32" fn GetDC(hWnd: ?win.HWND) ?win.HDC;
extern "user32" fn ReleaseDC(hWnd: ?win.HWND, hDC: ?win.HDC) win.INT;
extern "user32" fn SendInput(cInputs: c_uint, pInputs: [*]const INPUT, cbSize: c_int) c_uint;
extern "user32" fn GetSystemMetrics(nIndex: c_int) c_int;
extern "user32" fn GetAsyncKeyState(vKey: c_int) c_short;

// (GDI capture functions ถูกแทนที่ด้วย DXGI Desktop Duplication แล้ว)

extern "kernel32" fn Beep(dwFreq: win.DWORD, dwDuration: win.DWORD) win.BOOL;
extern "kernel32" fn GetConsoleWindow() ?win.HWND;
extern "user32" fn ShowWindow(hWnd: win.HWND, nCmdShow: c_int) win.BOOL;
const SW_HIDE: c_int = 0;

// ฟังก์ชันสำหรับ GUI Overlay (โค้ดเดิม)
extern "user32" fn RegisterClassExA(lpwcx: *const WNDCLASSEXA) win.ATOM;
// ฟังก์ชันปิดบังหน้าต่างจากโปรแกรมแคปจอและ OBS
extern "user32" fn SetWindowDisplayAffinity(hWnd: win.HWND, dwAffinity: win.DWORD) win.BOOL;
extern "user32" fn CreateWindowExA(dwExStyle: win.DWORD, lpClassName: [*:0]const u8, lpWindowName: ?[*:0]const u8, dwStyle: win.DWORD, x: c_int, y: c_int, nWidth: c_int, nHeight: c_int, hWndParent: ?win.HWND, hMenu: ?win.HANDLE, hInstance: ?win.HINSTANCE, lpParam: ?*anyopaque) ?win.HWND;
extern "user32" fn SetLayeredWindowAttributes(hwnd: win.HWND, crKey: win.DWORD, bAlpha: win.BYTE, dwFlags: win.DWORD) win.BOOL;
extern "user32" fn DefWindowProcA(hWnd: win.HWND, Msg: c_uint, wParam: win.WPARAM, lParam: win.LPARAM) win.LRESULT;
extern "user32" fn GetMessageA(lpMsg: *MSG, hWnd: ?win.HWND, wMsgFilterMin: c_uint, wMsgFilterMax: c_uint) win.BOOL;
extern "user32" fn TranslateMessage(lpMsg: *const MSG) win.BOOL;
extern "user32" fn DispatchMessageA(lpMsg: *const MSG) win.LRESULT;
extern "user32" fn SetTimer(hWnd: win.HWND, nIDEvent: usize, uElapse: c_uint, lpTimerFunc: ?*anyopaque) usize;
extern "user32" fn BeginPaint(hwnd: win.HWND, lpPaint: *PAINTSTRUCT) ?win.HDC;
extern "user32" fn EndPaint(hwnd: win.HWND, lpPaint: *const PAINTSTRUCT) win.BOOL;
extern "user32" fn InvalidateRect(hWnd: win.HWND, lpRect: ?*const RECT, bErase: win.BOOL) win.BOOL;
extern "user32" fn FillRect(hDC: win.HDC, lprc: *const RECT, hbr: ?win.HANDLE) c_int;
extern "gdi32" fn CreatePen(iStyle: c_int, cWidth: c_int, color: win.DWORD) ?win.HANDLE;
extern "gdi32" fn CreateSolidBrush(color: win.DWORD) ?win.HANDLE;
extern "gdi32" fn SelectObject(hdc: win.HDC, h: ?win.HANDLE) ?win.HANDLE;
extern "gdi32" fn DeleteObject(ho: ?win.HANDLE) win.BOOL;
extern "gdi32" fn MoveToEx(hdc: win.HDC, x: c_int, y: c_int, lppt: ?*anyopaque) win.BOOL;
extern "gdi32" fn LineTo(hdc: win.HDC, x: c_int, y: c_int) win.BOOL;
extern "gdi32" fn GetStockObject(i: c_int) ?win.HANDLE;
extern "ws2_32" fn recv(s: std.posix.socket_t, buf: [*]u8, len: c_int, flags: c_int) c_int;

// ========================================================== //
// โครงสร้างที่ต้องใช้คู่กับ Windows API (เพิ่มเติมสำหรับ BitBlt)
// ========================================================== //
pub const BITMAPINFOHEADER = extern struct { // สวนหวของไฟลภาพ Bitmap เพอบอกขนาดความละเอยดและชนดส
    biSize: win.DWORD,
    biWidth: c_long,
    biHeight: c_long,
    biPlanes: c_ushort,
    biBitCount: c_ushort,
    biCompression: win.DWORD,
    biSizeImage: win.DWORD,
    biXPelsPerMeter: c_long,
    biYPelsPerMeter: c_long,
    biClrUsed: win.DWORD,
    biClrImportant: win.DWORD,
};
pub const RGBQUAD = extern struct { rgbBlue: win.BYTE, rgbGreen: win.BYTE, rgbRed: win.BYTE, rgbReserved: win.BYTE }; // ตวเกบคาส RGB ตอ 1 พกเซล
pub const BITMAPINFO = extern struct { bmiHeader: BITMAPINFOHEADER, bmiColors: [1]RGBQUAD }; // โครงขอมลภาพ Bitmap ทงหมดรวมโครงหว

pub const WNDCLASSEXA = extern struct { cbSize: c_uint, style: c_uint, lpfnWndProc: *const anyopaque, cbClsExtra: c_int, cbWndExtra: c_int, hInstance: ?win.HINSTANCE, hIcon: ?win.HANDLE, hCursor: ?win.HANDLE, hbrBackground: ?win.HANDLE, lpszMenuName: ?[*:0]const u8, lpszClassName: [*:0]const u8, hIconSm: ?win.HANDLE }; // รปแบบคลาสของหนาตางตอนจะสงสราง
pub const MSG = extern struct { hwnd: win.HWND, message: c_uint, wParam: win.WPARAM, lParam: win.LPARAM, time: win.DWORD, pt: POINT }; // ขอความทวนโดวจะสงมาบอกหนาตางเราเมอมอะไรเปลยนแปลง
pub const POINT = extern struct { x: c_int, y: c_int }; // จดพกดแบบธรรมดา X และ Y
pub const RECT = extern struct { left: c_int, top: c_int, right: c_int, bottom: c_int }; // กรอบพนท 4 มมของหนาตางโปรแกรม
pub const PAINTSTRUCT = extern struct { hdc: win.HDC, fErase: win.BOOL, rcPaint: RECT, fRestore: win.BOOL, fIncUpdate: win.BOOL, rgbReserved: [32]win.BYTE }; // ขอมลตอนจะทาสหนาตาง (เชน กรอบแดงตอนเพนท)

pub const MOUSEINPUT = extern struct { dx: c_long, dy: c_long, mouseData: win.DWORD, dwFlags: win.DWORD, time: win.DWORD, dwExtraInfo: usize }; // โครงสรางสำหรบปอนขอมลจำลองการขยบเมาส
pub const INPUT = extern struct { type: win.DWORD, @"union": extern union { mi: MOUSEINPUT, pad: [24]u8 } }; // โครงสรางสำหรบรบขอมลจำลอง Input (เมาสคยบอรดรวมกน)

const INPUT_MOUSE: win.DWORD = 0; // รหสคำสงระบวาใชงานเมาส
const MOUSEEVENTF_MOVE: win.DWORD = 0x0001;
// (SRCCOPY และ DIB_RGB_COLORS ถูกลบออก เพราะไม่ใช้ GDI แล้ว)

const WS_EX_LAYERED: win.DWORD = 0x00080000;
const WS_EX_TRANSPARENT: win.DWORD = 0x00000020;
const WS_EX_TOPMOST: win.DWORD = 0x00000008;
const WS_EX_TOOLWINDOW: win.DWORD = 0x00000080;
const WS_POPUP: win.DWORD = 0x80000000;
const WS_VISIBLE: win.DWORD = 0x10000000;
const LWA_COLORKEY: win.DWORD = 0x00000001;
const NULL_BRUSH: c_int = 5;
const WDA_EXCLUDEFROMCAPTURE: win.DWORD = 0x00000011; // สำหรับ Windows 10 Ver 2004+ (ซ่อนแบบไม่ดำ, สตรีมไม่เห็น)
const WDA_MONITOR: win.DWORD = 0x00000001; // สำหรับซ่อนแบบถ้ายิงแคปจะติดจอดำ

// ========================================================== //
// ตัวแปร Global (หน้าเว็บจะมาแก้ตรงนี้)
// ========================================================== //
const Color = struct { r: u8, g: u8, b: u8 }; // โครงสรางสวนตวของเราเองเพอจดบนทกส

var config_mutex = std.Thread.Mutex{};
var g_fov_size: c_int = 200;
var g_tolerance: u8 = 20;
var g_show_overlay: bool = true;
var g_aimbot_enabled: bool = true;
var g_target_colors: [10]Color = undefined;
var g_target_count: usize = 0;
var g_smooth_factor: c_int = 4; // ตัวหารทอนความเร็วเมาส์ให้สมูทลื่น (ยิ่งมาก ยิ่งช้าแต่เนียน)
var g_max_speed: c_int = 15; // ความเร็วสูงสุดที่เมาส์ขยับได้ต่อเฟรม
var g_offset_x: c_int = 15; // ค่าชดเชยตำแหน่ง X (บวก = ขยับขวา)
var g_offset_y: c_int = 2; // ค่าชดเชยตำแหน่ง Y (บวก = ขยับลง)
var g_lock_key: c_int = 0x46; // ปุ่มล็อค (ค่าเริ่มต้น = F)

// ========================================================== //
// 1. Thread สำหรับเปิดเครื่องแม่ข่าย HTTP (Web UI Server) - โค้ดเดิม
// ========================================================== //
fn startHttpServer() !void {
    const address = try std.net.Address.parseIp4("127.0.0.1", 8080); // ตงคาทอย Localhost และเตรยมพอรต 8080
    var server = try address.listen(.{ .reuse_address = true }); // สงเปดเปดรบการเชอมตอจากเบราวเซอรหนาเวบ
    defer server.deinit();

    while (true) { // ลปไมมทสนสด (ทำงานจนกวาจะปดโปรแกรม)
        const conn = server.accept() catch continue; // หยดรอรบคนเชอมตอเขาหนาเวบ
        const thread = std.Thread.spawn(.{}, handleHttpRequest, .{conn}) catch {
            conn.stream.close();
            continue;
        };
        thread.detach();
    }
}

fn handleHttpRequest(conn: std.net.Server.Connection) void {
    defer conn.stream.close();
    var buffer: [8192]u8 = undefined;
    const bytes_read = recv(conn.stream.handle, &buffer, @intCast(buffer.len), 0); // รบขอความ (Request) ทสงมาจากเบราวเซอร
    if (bytes_read <= 0) return;
    const len: usize = @intCast(bytes_read);
    const request = buffer[0..len];

    if (std.mem.startsWith(u8, request, "GET / ")) {
        const file = @embedFile("frontend/index.html");
        _ = conn.stream.writeAll("HTTP/1.1 200 OK\r\nContent-Type: text/html\r\n\r\n" ++ file) catch return;
    } else if (std.mem.startsWith(u8, request, "GET /style.css")) {
        const file = @embedFile("frontend/style.css");
        _ = conn.stream.writeAll("HTTP/1.1 200 OK\r\nContent-Type: text/css\r\n\r\n" ++ file) catch return;
    } else if (std.mem.startsWith(u8, request, "GET /app.js")) {
        const file = @embedFile("frontend/app.js");
        _ = conn.stream.writeAll("HTTP/1.1 200 OK\r\nContent-Type: application/javascript\r\n\r\n" ++ file) catch return;
    } else if (std.mem.startsWith(u8, request, "GET /api/config")) {
        config_mutex.lock(); // ลอคตวแปรไมให Thread อนเขามากวนตอนกำลงเซฟคา
        var json_buf: [4096]u8 = undefined;
        var fbs = std.io.fixedBufferStream(&json_buf);
        const writer = fbs.writer();
        writer.print("{{\"fov_size\":{},\"tolerance\":{},\"show_overlay\":{},\"aimbot_enabled\":{},\"smooth_factor\":{},\"max_speed\":{},\"offset_x\":{},\"offset_y\":{},\"lock_key\":{},\"target_colors\":[", .{ g_fov_size, g_tolerance, g_show_overlay, g_aimbot_enabled, g_smooth_factor, g_max_speed, g_offset_x, g_offset_y, g_lock_key }) catch return;
        for (g_target_colors[0..g_target_count], 0..) |col, i| {
            if (i > 0) writer.writeAll(",") catch return;
            writer.print("{{\"r\":{},\"g\":{},\"b\":{}}}", .{ col.r, col.g, col.b }) catch return;
        }
        writer.writeAll("]}") catch return;
        config_mutex.unlock(); // ปลดลอคตวแปร
        _ = conn.stream.writeAll("HTTP/1.1 200 OK\r\nContent-Type: application/json\r\n\r\n") catch return;
        _ = conn.stream.writeAll(fbs.getWritten()) catch return;
    } else if (std.mem.startsWith(u8, request, "POST /api/config")) {
        if (std.mem.indexOf(u8, request, "\r\n\r\n")) |idx| {
            const body = request[idx + 4 ..];
            const TargetColorData = struct { r: u8, g: u8, b: u8 };
            const ConfigData = struct { fov_size: c_int, tolerance: u8, show_overlay: bool, aimbot_enabled: ?bool, smooth_factor: ?c_int = null, max_speed: ?c_int = null, offset_x: ?c_int = null, offset_y: ?c_int = null, lock_key: ?c_int = null, target_colors: []TargetColorData };
            const parsed = std.json.parseFromSlice(ConfigData, std.heap.page_allocator, body, .{ .ignore_unknown_fields = true }) catch return; // อานและถอดรหสรปแบบ JSON ทสงมาตงคาสหนาเวบ
            defer parsed.deinit();

            config_mutex.lock(); // ลอคตวแปรไมให Thread อนเขามากวนตอนกำลงเซฟคา
            g_fov_size = parsed.value.fov_size;
            g_tolerance = parsed.value.tolerance;
            g_show_overlay = parsed.value.show_overlay;
            if (parsed.value.aimbot_enabled) |en| g_aimbot_enabled = en;
            if (parsed.value.smooth_factor) |v| g_smooth_factor = v;
            if (parsed.value.max_speed) |v| g_max_speed = v;
            if (parsed.value.offset_x) |v| g_offset_x = v;
            if (parsed.value.offset_y) |v| g_offset_y = v;
            if (parsed.value.lock_key) |v| g_lock_key = v;
            g_target_count = @min(parsed.value.target_colors.len, 10);
            for (parsed.value.target_colors[0..g_target_count], 0..) |col, i| {
                g_target_colors[i] = Color{ .r = col.r, .g = col.g, .b = col.b };
            }
            config_mutex.unlock(); // ปลดลอคตวแปร
            _ = conn.stream.writeAll("HTTP/1.1 200 OK\r\n\r\n{}") catch return;
        }
    } else {
        _ = conn.stream.writeAll("HTTP/1.1 404 Not Found\r\n\r\nNot Found") catch return;
    }
}

// ========================================================== //
// 2. Thread สำหรับตรรกะตรวจจับสี (Aimbot) - ใช้ DXGI Desktop Duplication
// ========================================================== //
fn startAimbot() !void {
    const screen_width = GetSystemMetrics(0);
    const screen_height = GetSystemMetrics(1);
    const center_x = @divTrunc(screen_width, 2);
    const center_y = @divTrunc(screen_height, 2);

    var f1_pressed_last: bool = false;

    // จองพื้นที่หน่วยความจำ (Buffer) สำหรับเก็บค่าสีจากภาพที่แคปเจอร์
    const allocator = std.heap.page_allocator;
    const max_buffer_size: usize = 1920 * 1080 * 4;
    const pixel_buffer = try allocator.alloc(u8, max_buffer_size);
    defer allocator.free(pixel_buffer);

    // [DXGI] เริ่มต้นระบบจับภาพหน้าจอแบบ GPU (แทน GDI BitBlt)
    var dxgi = DxgiCapture{};
    if (!dxgi.init()) {
        std.debug.print(">> [DXGI] FAILED! Aimbot cannot start.\n", .{});
        return;
    }
    defer dxgi.deinit();

    // [TARGET-LOCK] ตัวแปรสำหรับจำเป้าที่ล็อคไว้ (ป้องกันเล็งสั่นไปมาระหว่างสองเป้า)
    var has_locked_target: bool = false;
    var locked_target_x: c_int = 0;
    var locked_target_y: c_int = 0;

    while (true) {
        const f1_state = GetAsyncKeyState(0x70) < 0; // VK_F1
        if (f1_state and !f1_pressed_last) {
            config_mutex.lock();
            g_aimbot_enabled = !g_aimbot_enabled;
            std.debug.print(">> Aimbot Toggled via F1: {}\n", .{g_aimbot_enabled});
            const enable_state = g_aimbot_enabled;
            config_mutex.unlock();

            // ส่งเสียงเตือน Beep (ความถี่, ระยะเวลา ms)
            if (enable_state) {
                _ = Beep(1000, 200); // ปี๊บเสียงสูง = เปิด
            } else {
                _ = Beep(500, 400); // ปี๊บเสียงต่ำยาว = ปิด
            }
        }
        f1_pressed_last = f1_state;

        config_mutex.lock();
        const l_lock_key = g_lock_key;
        config_mutex.unlock();

        if (GetAsyncKeyState(l_lock_key) < 0) {
            config_mutex.lock();
            const l_enabled = g_aimbot_enabled;
            const l_fov = g_fov_size;
            const l_tol = g_tolerance;
            const l_count = g_target_count;
            const l_smooth = g_smooth_factor;
            const l_max_spd = g_max_speed;
            const l_off_x = g_offset_x;
            const l_off_y = g_offset_y;
            var l_colors: [10]Color = undefined;
            for (g_target_colors[0..l_count], 0..) |c, i| l_colors[i] = c;
            config_mutex.unlock();

            if (!l_enabled or l_count == 0) continue;

            // คำนวณขอบเขตกรอบ FOV บนหน้าจอจริง
            const fov_u: c_uint = @intCast(l_fov);
            const sl: c_uint = @intCast(center_x - @divTrunc(l_fov, 2));
            const st: c_uint = @intCast(center_y - @divTrunc(l_fov, 2));

            // --- จับภาพด้วย DXGI (GPU, เร็ว 180+ FPS) ---
            if (!dxgi.captureRegion(sl, st, fov_u, fov_u, pixel_buffer.ptr)) {
                std.Thread.sleep(1 * std.time.ns_per_ms);
                continue; // ไม่มีเฟรมใหม่ ข้ามไป
            }
            // --- จบการจับภาพ (Pixel format: BGRA เหมือน BitBlt เดิม) ---

            var found = false;
            var target_x: c_int = 0;
            var target_y: c_int = 0;
            var best_dist: i64 = std.math.maxInt(i64);
            const fov_cx = @divTrunc(l_fov, 2);
            const fov_cy = @divTrunc(l_fov, 2);

            // [TARGET-LOCK] ตรวจสอบว่าเป้าเดิมที่ล็อคไว้ยังมีสีตรงอยู่ไหม
            var locked_still_valid = false;
            if (has_locked_target) {
                const lx = locked_target_x;
                const ly = locked_target_y;
                if (lx >= 2 and lx < l_fov - 2 and ly >= 2 and ly < l_fov - 2) {
                    const lidx = @as(usize, @intCast((ly * l_fov + lx) * 4));
                    const lpb = pixel_buffer[lidx];
                    const lpg = pixel_buffer[lidx + 1];
                    const lpr = pixel_buffer[lidx + 2];
                    for (l_colors[0..l_count]) |tc| {
                        if (@abs(@as(i16, lpr) - @as(i16, tc.r)) <= l_tol and
                            @abs(@as(i16, lpg) - @as(i16, tc.g)) <= l_tol and
                            @abs(@as(i16, lpb) - @as(i16, tc.b)) <= l_tol)
                        {
                            locked_still_valid = true;
                            break;
                        }
                    }
                }
            }

            // ถ้าเป้าเดิมยังอยู่ → ใช้ต่อเลย ไม่ต้องสแกนใหม่ (เร็วมาก + ไม่สั่น)
            if (locked_still_valid) {
                target_x = locked_target_x;
                target_y = locked_target_y;
                found = true;
            } else {
                // สแกนหาเป้าใหม่ทั้งกรอบ FOV
                var y: c_int = 2;
                while (y < l_fov - 2) : (y += 1) {
                    var x: c_int = 2;
                    while (x < l_fov - 2) : (x += 1) {
                        const idx = @as(usize, @intCast((y * l_fov + x) * 4));
                        const pb = pixel_buffer[idx];
                        const pg = pixel_buffer[idx + 1];
                        const pr = pixel_buffer[idx + 2];

                        for (l_colors[0..l_count]) |target_color| {
                            const dr = @abs(@as(i16, pr) - @as(i16, target_color.r));
                            if (dr > l_tol) continue;
                            const dg = @abs(@as(i16, pg) - @as(i16, target_color.g));
                            if (dg > l_tol) continue;
                            const db = @abs(@as(i16, pb) - @as(i16, target_color.b));

                            if (db <= l_tol) {
                                const dx_c = @as(i64, x - fov_cx);
                                const dy_c = @as(i64, y - fov_cy);
                                const dist = dx_c * dx_c + dy_c * dy_c;

                                if (dist < best_dist) {
                                    best_dist = dist;
                                    target_x = x;
                                    target_y = y;
                                    found = true;
                                }
                                break;
                            }
                        }
                    }
                }
                // อัปเดตเป้าที่ล็อคไว้
                if (found) {
                    locked_target_x = target_x;
                    locked_target_y = target_y;
                    has_locked_target = true;
                } else {
                    has_locked_target = false;
                }
            }

            if (found) {
                const fov_center = @divTrunc(l_fov, 2);
                const final_target_x = target_x + l_off_x;
                const final_target_y = target_y + l_off_y;

                var move_x = if (l_smooth > 0) @divTrunc(final_target_x - fov_center, l_smooth) else (final_target_x - fov_center);
                var move_y = if (l_smooth > 0) @divTrunc(final_target_y - fov_center, l_smooth) else (final_target_y - fov_center);

                if (move_x > l_max_spd) move_x = l_max_spd;
                if (move_x < -l_max_spd) move_x = -l_max_spd;
                if (move_y > l_max_spd) move_y = l_max_spd;
                if (move_y < -l_max_spd) move_y = -l_max_spd;

                if (move_x != 0 or move_y != 0) {
                    var inputs = [_]INPUT{INPUT{
                        .type = INPUT_MOUSE,
                        .@"union" = .{
                            .mi = MOUSEINPUT{
                                .dx = move_x,
                                .dy = move_y,
                                .mouseData = 0,
                                .dwFlags = MOUSEEVENTF_MOVE, // เคลื่อนที่แบบสัมพัทธ์ (Relative) สำหรับเกม FPS
                                .time = 0,
                                .dwExtraInfo = 0,
                            },
                        },
                    }};

                    _ = SendInput(1, &inputs, @as(c_int, @intCast(@sizeOf(INPUT))));

                    // [TARGET-LOCK] ชดเชยตำแหน่งเป้าล็อคตามการขยับเมาส์
                    // เมื่อเมาส์ขยับไป (move_x, move_y) เป้าใน FOV จะเลื่อนไป (-move_x, -move_y)
                    locked_target_x -= move_x;
                    locked_target_y -= move_y;
                }
            }
        }
        std.Thread.sleep(0 * std.time.ns_per_ms);
    }
}

// ========================================================== //
// 3. Thread หลัก - นำระบบวาดหน้าต่าง (GUI) ออกเพื่อความปลอดภัย 100%
// ========================================================== //

// ฟังก์ชันหลัก
pub fn main() !void {
    // [STEALTH] ซ่อนหน้าต่าง Console Command Prompt ทันทีที่เปิดโปรแกรม
    if (GetConsoleWindow()) |hwnd| {
        _ = ShowWindow(hwnd, SW_HIDE);
    }

    std.debug.print("==========================================\n", .{});
    std.debug.print(">> Color Aimbot Backend Running (No-Overlay Mode)!\n", .{});
    std.debug.print(">> Open http://localhost:8080 text to config.\n", .{});
    std.debug.print("==========================================\n", .{});

    const http_thread = try std.Thread.spawn(.{}, startHttpServer, .{});
    http_thread.detach();

    const aimbot_thread = try std.Thread.spawn(.{}, startAimbot, .{});
    aimbot_thread.detach();

    // เนื่องจากนำหน้าต่าง Overlay ออกเพื่อความปลอดภัยขั้นสูงสุด
    // โปรแกรมหลักจะลูปค้างไว้เฉยๆ เพื่อให้ Thread ลูกทำงานต่อไป
    while (true) {
        std.Thread.sleep(100 * std.time.ns_per_ms);
    }
}
