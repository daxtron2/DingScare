@echo off
rem Opens the DingScare flipbook builder.
setlocal
where pythonw >nul 2>nul
if errorlevel 1 (
	start "" python "%~dp0make_flipbook.py" --gui
) else (
	start "" pythonw "%~dp0make_flipbook.py" --gui
)
endlocal
