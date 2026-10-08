import os
import subprocess
import sys
import shutil

def find_pyinstaller():
    # Try sys.executable first
    try:
        res = subprocess.run([sys.executable, "-m", "PyInstaller", "--version"], capture_output=True, text=True)
        if res.returncode == 0:
            return [sys.executable, "-m", "PyInstaller"]
    except Exception:
        pass
    
    # Try Python 3.13 default path
    p313 = r"C:\Users\vishu\AppData\Local\Programs\Python\Python313\python.exe"
    if os.path.exists(p313):
        return [p313, "-m", "PyInstaller"]

    # Try pyinstaller in PATH
    pyinst = shutil.which("pyinstaller")
    if pyinst:
        return [pyinst]
    
    return [sys.executable, "-m", "PyInstaller"]

def build_exe():
    generator_dir = os.path.dirname(os.path.abspath(__file__))
    gui_script = os.path.join(generator_dir, "license_generator_gui.py")
    dist_dir = os.path.join(generator_dir, "dist")
    build_dir = os.path.join(generator_dir, "build")
    icon_path = os.path.abspath(os.path.join(generator_dir, "..", "..", "windows", "runner", "resources", "app_icon.ico"))
    private_key_path = os.path.join(generator_dir, "private_key.pem")

    print(f"[*] Building Standalone Single-File Admin License Generator EXE...")
    print(f"    Script: {gui_script}")
    print(f"    Private Key: {private_key_path}")

    pyinstaller_cmd = find_pyinstaller()

    cmd = pyinstaller_cmd + [
        "--noconfirm",
        "--clean",
        "--onefile",
        "--windowed",
        "--add-data", f"{private_key_path};.",
        "--name", "ApexDesk_License_Generator",
        "--distpath", dist_dir,
        "--workpath", build_dir,
    ]

    if os.path.exists(icon_path):
        print(f"    Icon: {icon_path}")
        cmd.extend(["--icon", icon_path])

    cmd.append(gui_script)

    print("[*] Running command: " + " ".join(cmd))
    result = subprocess.run(cmd, cwd=generator_dir)

    if result.returncode == 0:
        exe_path = os.path.join(dist_dir, "ApexDesk_License_Generator.exe")
        print(f"\n[OK] SUCCESS! Single standalone EXE built at:\n{exe_path}")
        print(f"     File Size: {os.path.getsize(exe_path) / (1024 * 1024):.2f} MB")
    else:
        print(f"\n[ERROR] PyInstaller build failed with exit code: {result.returncode}")

if __name__ == "__main__":
    build_exe()
