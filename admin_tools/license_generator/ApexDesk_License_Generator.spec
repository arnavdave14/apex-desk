# -*- mode: python ; coding: utf-8 -*-


a = Analysis(
    ['c:/flutterdev/project/project_office/admin_tools/license_generator/license_generator_gui.py'],
    pathex=[],
    binaries=[],
    datas=[('c:/flutterdev/project/project_office/admin_tools/license_generator/private_key.pem', '.')],
    hiddenimports=[],
    hookspath=[],
    hooksconfig={},
    runtime_hooks=[],
    excludes=[],
    noarchive=False,
    optimize=0,
)
pyz = PYZ(a.pure)

exe = EXE(
    pyz,
    a.scripts,
    a.binaries,
    a.datas,
    [],
    name='ApexDesk_License_Generator',
    debug=False,
    bootloader_ignore_signals=False,
    strip=False,
    upx=True,
    upx_exclude=[],
    runtime_tmpdir=None,
    console=False,
    disable_windowed_traceback=False,
    argv_emulation=False,
    target_arch=None,
    codesign_identity=None,
    entitlements_file=None,
    icon=['c:/flutterdev/project/project_office/windows/runner/resources/app_icon.ico'],
)
