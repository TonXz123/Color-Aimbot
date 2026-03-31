// ตัวแปรอ้างอิงไปยังส่วนประกอบต่างๆ บนหน้าเว็บ
const fovSizeInput = document.getElementById('fov-size');
const fovValueText = document.getElementById('fov-value');
const toleranceInput = document.getElementById('tolerance');
const tolValueText = document.getElementById('tol-value');
const colorList = document.getElementById('color-list');
const addColorBtn = document.getElementById('add-color-btn');
const aimbotToggle = document.getElementById('aimbot-toggle');
const overlayToggle = document.getElementById('overlay-toggle');
const applyBtn = document.getElementById('apply-btn');
const statusMsg = document.getElementById('status-message');
const smoothInput = document.getElementById('smooth-factor');
const smoothValueText = document.getElementById('smooth-value');
const maxSpeedInput = document.getElementById('max-speed');
const speedValueText = document.getElementById('speed-value');
const offsetXInput = document.getElementById('offset-x');
const offxValueText = document.getElementById('offx-value');
const offsetYInput = document.getElementById('offset-y');
const offyValueText = document.getElementById('offy-value');
const lockKeyBtn = document.getElementById('lock-key-btn');

// ========== Lock Key Binding ==========
// ค่า VK Code ปัจจุบัน (ค่าเริ่มต้น = 0x46 = F)
let currentLockKeyVk = 0x46;
let isListeningForKey = false;

// แผนที่ JS event.code -> Windows VK code
const KEY_TO_VK = {
    'KeyA': 0x41, 'KeyB': 0x42, 'KeyC': 0x43, 'KeyD': 0x44, 'KeyE': 0x45, 'KeyF': 0x46,
    'KeyG': 0x47, 'KeyH': 0x48, 'KeyI': 0x49, 'KeyJ': 0x4A, 'KeyK': 0x4B, 'KeyL': 0x4C,
    'KeyM': 0x4D, 'KeyN': 0x4E, 'KeyO': 0x4F, 'KeyP': 0x50, 'KeyQ': 0x51, 'KeyR': 0x52,
    'KeyS': 0x53, 'KeyT': 0x54, 'KeyU': 0x55, 'KeyV': 0x56, 'KeyW': 0x57, 'KeyX': 0x58,
    'KeyY': 0x59, 'KeyZ': 0x5A,
    'Digit0': 0x30, 'Digit1': 0x31, 'Digit2': 0x32, 'Digit3': 0x33, 'Digit4': 0x34,
    'Digit5': 0x35, 'Digit6': 0x36, 'Digit7': 0x37, 'Digit8': 0x38, 'Digit9': 0x39,
    'F1': 0x70, 'F2': 0x71, 'F3': 0x72, 'F4': 0x73, 'F5': 0x74, 'F6': 0x75,
    'F7': 0x76, 'F8': 0x77, 'F9': 0x78, 'F10': 0x79, 'F11': 0x7A, 'F12': 0x7B,
    'ShiftLeft': 0xA0, 'ShiftRight': 0xA1, 'ControlLeft': 0xA2, 'ControlRight': 0xA3,
    'AltLeft': 0xA4, 'AltRight': 0xA5,
    'Space': 0x20, 'CapsLock': 0x14, 'Tab': 0x09,
    'Backquote': 0xC0, 'Minus': 0xBD, 'Equal': 0xBB,
    'BracketLeft': 0xDB, 'BracketRight': 0xDD, 'Backslash': 0xDC,
    'Semicolon': 0xBA, 'Quote': 0xDE, 'Comma': 0xBC, 'Period': 0xBE, 'Slash': 0xBF,
};

// แผนที่ VK code -> ชื่อปุ่มแสดงผล
const VK_TO_NAME = {};
for (const [code, vk] of Object.entries(KEY_TO_VK)) {
    // ตัดคำนำหน้า Key/Digit ออก
    let name = code.replace(/^Key/, '').replace(/^Digit/, '');
    if (code === 'ShiftLeft') name = 'L-Shift';
    if (code === 'ShiftRight') name = 'R-Shift';
    if (code === 'ControlLeft') name = 'L-Ctrl';
    if (code === 'ControlRight') name = 'R-Ctrl';
    if (code === 'AltLeft') name = 'L-Alt';
    if (code === 'AltRight') name = 'R-Alt';
    if (code === 'Backquote') name = '`';
    if (code === 'Semicolon') name = ';';
    if (code === 'Quote') name = "'";
    if (code === 'Comma') name = ',';
    if (code === 'Period') name = '.';
    if (code === 'Slash') name = '/';
    if (code === 'Backslash') name = '\\';
    if (code === 'BracketLeft') name = '[';
    if (code === 'BracketRight') name = ']';
    if (code === 'Minus') name = '-';
    if (code === 'Equal') name = '=';
    if (code === 'CapsLock') name = 'CapsLock';
    if (code === 'Tab') name = 'Tab';
    if (code === 'Space') name = 'Space';
    if (!VK_TO_NAME[vk]) VK_TO_NAME[vk] = name;
}

function getKeyNameFromVk(vk) {
    return VK_TO_NAME[vk] || ('0x' + vk.toString(16).toUpperCase());
}

// เมื่อคลิกปุ่ม Lock Key → เข้าโหมดรอกดปุ่ม
lockKeyBtn.addEventListener('click', () => {
    isListeningForKey = true;
    lockKeyBtn.textContent = '...';
    lockKeyBtn.classList.add('listening');
});

// จับ keydown ทั้งหน้าเว็บ
document.addEventListener('keydown', (e) => {
    if (!isListeningForKey) return;
    e.preventDefault();
    const vk = KEY_TO_VK[e.code];
    if (vk !== undefined) {
        currentLockKeyVk = vk;
        lockKeyBtn.textContent = getKeyNameFromVk(vk);
    } else {
        lockKeyBtn.textContent = e.code;
    }
    isListeningForKey = false;
    lockKeyBtn.classList.remove('listening');
});

// ฟังก์ชันแปลงสีฐาน 16 (Hex #RRGGBB) เป็น Object ที่มี r, g, b
function hexToRgb(hex) {
    // ลบตัว # ออกจากหน้า string
    const result = /^#?([a-f\d]{2})([a-f\d]{2})([a-f\d]{2})$/i.exec(hex);
    return result ? {
        r: parseInt(result[1], 16),
        g: parseInt(result[2], 16),
        b: parseInt(result[3], 16)
    } : null;
}

// อัปเดตตัวเลขแบบ Real-time เวลาผู้ใช้เลื่อนแถบ Slider
fovSizeInput.addEventListener('input', (e) => fovValueText.textContent = e.target.value);
toleranceInput.addEventListener('input', (e) => tolValueText.textContent = e.target.value);
smoothInput.addEventListener('input', (e) => smoothValueText.textContent = e.target.value);
maxSpeedInput.addEventListener('input', (e) => speedValueText.textContent = e.target.value);
offsetXInput.addEventListener('input', (e) => offxValueText.textContent = e.target.value);
offsetYInput.addEventListener('input', (e) => offyValueText.textContent = e.target.value);

// --- ระบบเพิ่มลดสีหลายสี ---
// สร้างกล่องสีใหม่ 1 อันใน UI
function createColorPicker(hexValue) {
    const div = document.createElement('div');
    div.style.display = 'flex';
    div.style.alignItems = 'center';
    div.style.marginBottom = '5px';
    
    const input = document.createElement('input');
    input.type = 'color';
    input.value = hexValue;
    input.className = 'color-item';
    
    // เลือกกล่องสีแล้วให้ลบตัวเองทิ้งได้ถ้ามีเกิน 1 กล่อง
    const removeBtn = document.createElement('button');
    removeBtn.textContent = 'x';
    removeBtn.style.marginLeft = '5px';
    removeBtn.style.padding = '5px 10px';
    removeBtn.style.background = '#ef4444';
    removeBtn.style.flex = '0';
    
    removeBtn.onclick = () => {
        if (colorList.children.length > 1) {
            div.remove();
        }
    };
    
    div.appendChild(input);
    div.appendChild(removeBtn);
    colorList.appendChild(div);
}

addColorBtn.addEventListener('click', () => {
    createColorPicker('#ff0000'); // ค่าสีแดงเริ่มต้น
});

// ฟังก์ชันสำหรับส่งข้อมูลการตั้งค่าทั้งหมดไปยัง Zig Backend
async function sendConfigToBackend() {
    // กวาดหาสีทุกกล่องที่มีอยู่บนหน้าจอ
    const colorInputs = document.querySelectorAll('.color-item');
    const targetColors = Array.from(colorInputs).map(input => hexToRgb(input.value)).filter(c => c !== null);
    
    // สร้าง Object ข้อมูลเตรียมส่ง
    const config = {
        fov_size: parseInt(fovSizeInput.value),
        tolerance: parseInt(toleranceInput.value),
        target_colors: targetColors,
        aimbot_enabled: aimbotToggle.checked,
        show_overlay: overlayToggle.checked,
        smooth_factor: parseInt(smoothInput.value),
        max_speed: parseInt(maxSpeedInput.value),
        offset_x: parseInt(offsetXInput.value),
        offset_y: parseInt(offsetYInput.value),
        lock_key: currentLockKeyVk
    };

    try {
        // ใช้ fetch API ส่ง Request แบบ POST ไปที่ Endpoint /api/config
        // (เราจะเขียนเตรียมรับที่ฝั่ง Zig ในไฟล์ main.zig)
        const response = await fetch('/api/config', {
            method: 'POST',
            headers: {
                'Content-Type': 'application/json',
            },
            body: JSON.stringify(config) // แปลง Object เป็น JSON String
        });

        if (response.ok) {
            // แสดงข้อความสำเร็จ
            statusMsg.textContent = "Settings applied successfully!";
            statusMsg.style.color = "#10b981"; // สีเขียว
        } else {
            throw new Error(`Server returned ${response.status}`);
        }
    } catch (error) {
        // กรณีเชื่อมต่อเซิร์ฟเวอร์ไม่ได้
        console.error("Failed to send config:", error);
        statusMsg.textContent = "Error: Cannot connect to backend!";
        statusMsg.style.color = "#ef4444"; // สีแดง
    }

    // ลบข้อความสถานะทิ้งเมื่อผ่านไป 2 วินาที
    setTimeout(() => {
        statusMsg.textContent = "";
    }, 2000);
}

// เมื่อกดปุ่ม Apply ขอให้รันฟังก์ชันส่งข้อมูล
applyBtn.addEventListener('click', sendConfigToBackend);

// เรียกข้อมูลเริ่มต้นจากเซิร์ฟเวอร์เมื่อหน้าเว็บโหลดเสร็จ (เผื่ออยากจำค่าไว้)
window.addEventListener('DOMContentLoaded', async () => {
    try {
        const response = await fetch('/api/config');
        if (response.ok) {
            const data = await response.json();
            
            // อัปเดตข้อมูลบนหน้าเว็บให้ตรงกับเซิร์ฟเวอร์
            fovSizeInput.value = data.fov_size;
            fovValueText.textContent = data.fov_size;
            
            toleranceInput.value = data.tolerance;
            tolValueText.textContent = data.tolerance;
            
            aimbotToggle.checked = data.aimbot_enabled !== undefined ? data.aimbot_enabled : true;
            overlayToggle.checked = data.show_overlay;
            
            if (data.smooth_factor !== undefined) { smoothInput.value = data.smooth_factor; smoothValueText.textContent = data.smooth_factor; }
            if (data.max_speed !== undefined) { maxSpeedInput.value = data.max_speed; speedValueText.textContent = data.max_speed; }
            if (data.offset_x !== undefined) { offsetXInput.value = data.offset_x; offxValueText.textContent = data.offset_x; }
            if (data.offset_y !== undefined) { offsetYInput.value = data.offset_y; offyValueText.textContent = data.offset_y; }
            if (data.lock_key !== undefined) { currentLockKeyVk = data.lock_key; lockKeyBtn.textContent = getKeyNameFromVk(data.lock_key); }
            
            // ล้างหน้าจอแล้วสร้างกล่องสีตามที่เซิร์ฟเวอร์จำไว้
            colorList.innerHTML = '';
            if (data.target_colors && data.target_colors.length > 0) {
                data.target_colors.forEach(col => {
                    const hexColor = "#" + ((1 << 24) + (col.r << 16) + (col.g << 8) + col.b).toString(16).slice(1);
                    createColorPicker(hexColor);
                });
            } else {
                createColorPicker('#ff0000');
            }
        }
    } catch (e) {
        console.log("Could not fetch initial config, using defaults.");
        createColorPicker('#ff0000');
    }
});
