// ========================================================== //
// DXGI Desktop Duplication - จับภาพหน้าจอผ่าน GPU (180+ FPS)
// แทนที่ GDI BitBlt ที่ช้าและใช้ CPU
// ========================================================== //
const std = @import("std");
const win = std.os.windows;

// ========================================================== //
// Type Definitions & Constants
// ========================================================== //
pub const HRESULT = c_long;
pub const GUID = extern struct { Data1: u32, Data2: u16, Data3: u16, Data4: [8]u8 };

fn SUCCEEDED(hr: HRESULT) bool {
    return hr >= 0;
}

// COM Interface GUIDs
const IID_IDXGIFactory1 = GUID{ .Data1 = 0x770aae78, .Data2 = 0xf26f, .Data3 = 0x4dba, .Data4 = .{ 0xa8, 0x29, 0x25, 0x3c, 0x83, 0xd1, 0xb3, 0x87 } };
const IID_IDXGIOutput1 = GUID{ .Data1 = 0x00cddea8, .Data2 = 0x939b, .Data3 = 0x4b83, .Data4 = .{ 0xa3, 0x40, 0xa6, 0x85, 0x22, 0x66, 0x66, 0xcc } };
const IID_ID3D11Texture2D = GUID{ .Data1 = 0x6f15aaf2, .Data2 = 0xd208, .Data3 = 0x4e89, .Data4 = .{ 0x9a, 0xb4, 0x48, 0x95, 0x35, 0xd3, 0x4f, 0x9c } };

// D3D11 Constants
const D3D_DRIVER_TYPE_UNKNOWN: c_uint = 0;
const D3D_FEATURE_LEVEL_11_0: c_uint = 0xb000;
const D3D11_SDK_VERSION: c_uint = 7;
const D3D11_USAGE_STAGING: c_uint = 3;
const D3D11_CPU_ACCESS_READ: c_uint = 0x20000;
const D3D11_MAP_READ: c_uint = 1;
const DXGI_FORMAT_B8G8R8A8_UNORM: c_uint = 87;

// ========================================================== //
// D3D11 Structures
// ========================================================== //
pub const DXGI_SAMPLE_DESC = extern struct { Count: c_uint, Quality: c_uint };

pub const D3D11_TEXTURE2D_DESC = extern struct {
    Width: c_uint,
    Height: c_uint,
    MipLevels: c_uint,
    ArraySize: c_uint,
    Format: c_uint,
    SampleDesc: DXGI_SAMPLE_DESC,
    Usage: c_uint,
    BindFlags: c_uint,
    CPUAccessFlags: c_uint,
    MiscFlags: c_uint,
};

pub const D3D11_MAPPED_SUBRESOURCE = extern struct {
    pData: ?[*]u8,
    RowPitch: c_uint,
    DepthPitch: c_uint,
};

pub const D3D11_BOX = extern struct {
    left: c_uint,
    top: c_uint,
    front: c_uint,
    right: c_uint,
    bottom: c_uint,
    back: c_uint,
};

pub const DXGI_OUTDUPL_POINTER_POSITION = extern struct {
    Position: extern struct { x: c_long, y: c_long },
    Visible: win.BOOL,
};

pub const DXGI_OUTDUPL_FRAME_INFO = extern struct {
    LastPresentTime: i64,
    LastMouseUpdateTime: i64,
    AccumulatedFrames: c_uint,
    RectsCoalesced: win.BOOL,
    ProtectedContentMaskedOut: win.BOOL,
    PointerPosition: DXGI_OUTDUPL_POINTER_POSITION,
    TotalMetadataBufferSize: c_uint,
    PointerShapeBufferSize: c_uint,
};

// ========================================================== //
// COM Interface - ใช้วิธี VTable Index (เรียก method ผ่าน index ตรงๆ)
// เพราะ COM vtable คืออาร์เรย์ของ function pointer เรียงตามลำดับ
// ========================================================== //
const ComObj = extern struct {
    lpVtbl: [*]const usize,
};

// Helper: เรียก COM method จาก vtable index
fn comRelease(obj: *ComObj) void {
    const func: *const fn (*ComObj) callconv(.c) u32 = @ptrFromInt(obj.lpVtbl[2]);
    _ = func(obj);
}

fn comQueryInterface(obj: *ComObj, riid: *const GUID, out: *?*ComObj) HRESULT {
    const func: *const fn (*ComObj, *const GUID, *?*ComObj) callconv(.c) HRESULT = @ptrFromInt(obj.lpVtbl[0]);
    return func(obj, riid, out);
}

// ========================================================== //
// External DLL Functions
// ========================================================== //
extern "dxgi" fn CreateDXGIFactory1(riid: *const GUID, ppFactory: *?*ComObj) callconv(.c) HRESULT;
extern "d3d11" fn D3D11CreateDevice(
    pAdapter: ?*ComObj,
    DriverType: c_uint,
    Software: ?win.HMODULE,
    Flags: c_uint,
    pFeatureLevels: ?[*]const c_uint,
    FeatureLevels: c_uint,
    SDKVersion: c_uint,
    ppDevice: *?*ComObj,
    pFeatureLevel: ?*c_uint,
    ppImmediateContext: *?*ComObj,
) callconv(.c) HRESULT;

// ========================================================== //
// VTable Indices (ตำแหน่งของ method ในตาราง vtable ของแต่ละ interface)
// ========================================================== //
// IDXGIFactory1: EnumAdapters = index 7
// IDXGIAdapter:  EnumOutputs  = index 7
// IDXGIOutput1:  DuplicateOutput = index 22
// IDXGIOutputDuplication: AcquireNextFrame = 8, ReleaseFrame = 14
// ID3D11Device: CreateTexture2D = index 5
// ID3D11DeviceContext: Map = 14, Unmap = 15, CopySubresourceRegion = 46

// ========================================================== //
// DxgiCapture - โครงสร้างหลักสำหรับจับภาพหน้าจอ
// ========================================================== //
pub const DxgiCapture = struct {
    factory: ?*ComObj = null,
    adapter: ?*ComObj = null,
    output: ?*ComObj = null,
    output1: ?*ComObj = null,
    device: ?*ComObj = null,
    context: ?*ComObj = null,
    duplication: ?*ComObj = null,
    staging_tex: ?*ComObj = null,
    staging_width: c_uint = 0,
    staging_height: c_uint = 0,
    screen_width: c_uint = 0,
    screen_height: c_uint = 0,

    /// เริ่มต้นระบบ DXGI ทั้งหมด (สร้าง Factory → Adapter → Output → D3D11 Device → Duplication)
    pub fn init(self: *DxgiCapture) bool {
        std.debug.print(">> [DXGI] Initializing Desktop Duplication...\n", .{});

        // 1. สร้าง DXGI Factory
        var hr = CreateDXGIFactory1(&IID_IDXGIFactory1, &self.factory);
        if (!SUCCEEDED(hr)) {
            std.debug.print(">> [DXGI] CreateDXGIFactory1 FAILED: 0x{X}\n", .{@as(u32, @bitCast(hr))});
            return false;
        }

        // 2. ดึง Adapter ตัวแรก (การ์ดจอ) - vtable index 7 = EnumAdapters
        const enumAdapters: *const fn (*ComObj, c_uint, *?*ComObj) callconv(.c) HRESULT =
            @ptrFromInt(self.factory.?.lpVtbl[7]);
        hr = enumAdapters(self.factory.?, 0, &self.adapter);
        if (!SUCCEEDED(hr)) {
            std.debug.print(">> [DXGI] EnumAdapters FAILED: 0x{X}\n", .{@as(u32, @bitCast(hr))});
            return false;
        }

        // 3. ดึง Output ตัวแรก (จอภาพ) - vtable index 7 = EnumOutputs
        const enumOutputs: *const fn (*ComObj, c_uint, *?*ComObj) callconv(.c) HRESULT =
            @ptrFromInt(self.adapter.?.lpVtbl[7]);
        hr = enumOutputs(self.adapter.?, 0, &self.output);
        if (!SUCCEEDED(hr)) {
            std.debug.print(">> [DXGI] EnumOutputs FAILED: 0x{X}\n", .{@as(u32, @bitCast(hr))});
            return false;
        }

        // 4. QueryInterface เพื่อแปลงเป็น IDXGIOutput1
        hr = comQueryInterface(self.output.?, &IID_IDXGIOutput1, &self.output1);
        if (!SUCCEEDED(hr)) {
            std.debug.print(">> [DXGI] QueryInterface IDXGIOutput1 FAILED: 0x{X}\n", .{@as(u32, @bitCast(hr))});
            return false;
        }

        // 5. สร้าง D3D11 Device + Context
        const feature_levels = [_]c_uint{D3D_FEATURE_LEVEL_11_0};
        hr = D3D11CreateDevice(
            self.adapter,
            D3D_DRIVER_TYPE_UNKNOWN,
            null,
            0,
            &feature_levels,
            1,
            D3D11_SDK_VERSION,
            &self.device,
            null,
            &self.context,
        );
        if (!SUCCEEDED(hr)) {
            std.debug.print(">> [DXGI] D3D11CreateDevice FAILED: 0x{X}\n", .{@as(u32, @bitCast(hr))});
            return false;
        }

        // 6. สร้าง OutputDuplication - vtable index 22 = DuplicateOutput
        const duplicateOutput: *const fn (*ComObj, ?*ComObj, *?*ComObj) callconv(.c) HRESULT =
            @ptrFromInt(self.output1.?.lpVtbl[22]);
        hr = duplicateOutput(self.output1.?, self.device, &self.duplication);
        if (!SUCCEEDED(hr)) {
            std.debug.print(">> [DXGI] DuplicateOutput FAILED: 0x{X}\n", .{@as(u32, @bitCast(hr))});
            return false;
        }

        std.debug.print(">> [DXGI] Desktop Duplication initialized successfully!\n", .{});
        return true;
    }

    /// สร้าง Duplication ใหม่เมื่อเกิด ACCESS_LOST (จอเปลี่ยน mode/resolution)
    fn recreateDuplication(self: *DxgiCapture) void {
        // ปล่อย staging texture เก่า (ขนาดจออาจเปลี่ยน)
        if (self.staging_tex) |t| {
            comRelease(t);
            self.staging_tex = null;
            self.staging_width = 0;
            self.staging_height = 0;
        }
        // ปล่อย duplication เก่า
        if (self.duplication) |d| comRelease(d);
        self.duplication = null;

        // สร้าง Duplication ใหม่ - vtable index 22 = DuplicateOutput
        if (self.output1) |out1| {
            if (self.device) |dev| {
                const duplicateOutput: *const fn (*ComObj, ?*ComObj, *?*ComObj) callconv(.c) HRESULT =
                    @ptrFromInt(out1.lpVtbl[22]);
                const hr = duplicateOutput(out1, dev, &self.duplication);
                if (SUCCEEDED(hr)) {
                    std.debug.print(">> [DXGI] Duplication recreated successfully!\n", .{});
                } else {
                    std.debug.print(">> [DXGI] Duplication recreate FAILED: 0x{X}\n", .{@as(u32, @bitCast(hr))});
                }
            }
        }
    }

    /// สร้าง staging texture สำหรับอ่าน pixel จาก CPU (สร้างใหม่เมื่อ FOV เปลี่ยน)
    fn ensureStagingTexture(self: *DxgiCapture, width: c_uint, height: c_uint) bool {
        if (self.staging_tex != null and self.staging_width == width and self.staging_height == height) {
            return true; // ใช้ตัวเดิมได้
        }
        // ปล่อยตัวเก่า
        if (self.staging_tex) |tex| comRelease(tex);
        self.staging_tex = null;

        var desc = std.mem.zeroes(D3D11_TEXTURE2D_DESC);
        desc.Width = width;
        desc.Height = height;
        desc.MipLevels = 1;
        desc.ArraySize = 1;
        desc.Format = DXGI_FORMAT_B8G8R8A8_UNORM;
        desc.SampleDesc = .{ .Count = 1, .Quality = 0 };
        desc.Usage = D3D11_USAGE_STAGING;
        desc.CPUAccessFlags = D3D11_CPU_ACCESS_READ;

        // ID3D11Device::CreateTexture2D = vtable index 5
        const createTex: *const fn (*ComObj, *const D3D11_TEXTURE2D_DESC, ?*anyopaque, *?*ComObj) callconv(.c) HRESULT =
            @ptrFromInt(self.device.?.lpVtbl[5]);
        const hr = createTex(self.device.?, &desc, null, &self.staging_tex);
        if (!SUCCEEDED(hr)) {
            std.debug.print(">> [DXGI] CreateTexture2D FAILED: 0x{X}\n", .{@as(u32, @bitCast(hr))});
            return false;
        }
        self.staging_width = width;
        self.staging_height = height;
        return true;
    }

    /// จับภาพเฉพาะกรอบ FOV จากหน้าจอ แล้วคัดลอกลง pixel_buffer
    /// คืนค่า true ถ้าจับภาพสำเร็จ, false ถ้าไม่มีเฟรมใหม่หรือเกิดข้อผิดพลาด
    pub fn captureRegion(self: *DxgiCapture, src_x: c_uint, src_y: c_uint, width: c_uint, height: c_uint, pixel_buffer: [*]u8) bool {
        if (self.duplication == null or self.device == null or self.context == null) return false;

        // สร้าง/รีไซส์ staging texture ถ้าจำเป็น
        if (!self.ensureStagingTexture(width, height)) return false;

        // 1. AcquireNextFrame (vtable index 8) - ดึงเฟรมล่าสุดจาก GPU
        var frame_info = std.mem.zeroes(DXGI_OUTDUPL_FRAME_INFO);
        var desktop_resource: ?*ComObj = null;
        const acquireFrame: *const fn (*ComObj, c_uint, *DXGI_OUTDUPL_FRAME_INFO, *?*ComObj) callconv(.c) HRESULT =
            @ptrFromInt(self.duplication.?.lpVtbl[8]);
        var hr = acquireFrame(self.duplication.?, 0, &frame_info, &desktop_resource); // timeout 100ms

        if (!SUCCEEDED(hr)) {
            const err_code = @as(u32, @bitCast(hr));
            if (err_code == 0x887A0026) {
                self.recreateDuplication();
            }
            return false;
        }
        defer {
            // ReleaseFrame (vtable index 14)
            const releaseFrame: *const fn (*ComObj) callconv(.c) HRESULT =
                @ptrFromInt(self.duplication.?.lpVtbl[14]);
            _ = releaseFrame(self.duplication.?);
        }
        defer if (desktop_resource) |res| comRelease(res);

        // 2. QueryInterface เพื่อแปลง IDXGIResource → ID3D11Texture2D
        var desktop_tex: ?*ComObj = null;
        hr = comQueryInterface(desktop_resource.?, &IID_ID3D11Texture2D, &desktop_tex);
        if (!SUCCEEDED(hr)) return false;
        defer if (desktop_tex) |tex| comRelease(tex);

        // 3. CopySubresourceRegion (vtable index 46) - ก๊อปเฉพาะกรอบ FOV
        const box = D3D11_BOX{
            .left = src_x,
            .top = src_y,
            .front = 0,
            .right = src_x + width,
            .bottom = src_y + height,
            .back = 1,
        };
        const copySub: *const fn (*ComObj, ?*ComObj, c_uint, c_uint, c_uint, c_uint, ?*ComObj, c_uint, ?*const D3D11_BOX) callconv(.c) void =
            @ptrFromInt(self.context.?.lpVtbl[46]);
        copySub(self.context.?, self.staging_tex, 0, 0, 0, 0, desktop_tex, 0, &box);

        // 4. Map (vtable index 14) - อ่าน pixel จาก staging texture
        var mapped = std.mem.zeroes(D3D11_MAPPED_SUBRESOURCE);
        const mapFn: *const fn (*ComObj, ?*ComObj, c_uint, c_uint, c_uint, *D3D11_MAPPED_SUBRESOURCE) callconv(.c) HRESULT =
            @ptrFromInt(self.context.?.lpVtbl[14]);
        hr = mapFn(self.context.?, self.staging_tex, 0, D3D11_MAP_READ, 0, &mapped);
        if (!SUCCEEDED(hr)) return false;

        // 5. คัดลอก pixel data ลง buffer (BGRA format เหมือน BitBlt เดิม)
        if (mapped.pData) |src_data| {
            const dst_row_bytes: usize = @as(usize, width) * 4;
            const src_pitch: usize = @as(usize, mapped.RowPitch);
            var row: usize = 0;
            while (row < @as(usize, height)) : (row += 1) {
                const dst_offset = row * dst_row_bytes;
                const src_offset = row * src_pitch;
                @memcpy(pixel_buffer[dst_offset..][0..dst_row_bytes], src_data[src_offset..][0..dst_row_bytes]);
            }
        } else {
            const unmapFn2: *const fn (*ComObj, ?*ComObj, c_uint) callconv(.c) void =
                @ptrFromInt(self.context.?.lpVtbl[15]);
            unmapFn2(self.context.?, self.staging_tex, 0);
            return false;
        }

        // 6. Unmap (vtable index 15)
        const unmapFn: *const fn (*ComObj, ?*ComObj, c_uint) callconv(.c) void =
            @ptrFromInt(self.context.?.lpVtbl[15]);
        unmapFn(self.context.?, self.staging_tex, 0);

        return true;
    }

    /// ปล่อย COM objects ทั้งหมด
    pub fn deinit(self: *DxgiCapture) void {
        if (self.staging_tex) |t| comRelease(t);
        if (self.duplication) |d| comRelease(d);
        if (self.context) |c| comRelease(c);
        if (self.device) |d| comRelease(d);
        if (self.output1) |o| comRelease(o);
        if (self.output) |o| comRelease(o);
        if (self.adapter) |a| comRelease(a);
        if (self.factory) |f| comRelease(f);
        self.* = .{};
    }
};
