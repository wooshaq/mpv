@echo off
rem mpv WsQ - usuniecie rejestracji z Windows (biezacy uzytkownik).
reg delete "HKCU\Software\Classes\Applications\mpv-wsq.exe" /f >nul 2>&1
reg delete "HKCU\Software\Classes\mpvwsq.media" /f >nul 2>&1
reg delete "HKCU\Software\Clients\Media\mpv WsQ" /f >nul 2>&1
reg delete "HKCU\Software\RegisteredApplications" /v "mpv WsQ" /f >nul 2>&1
for %%E in (mkv mk3d mka mp4 m4v m4a mov avi wmv webm flv ts m2ts mts mpg mpeg vob ogv 3gp mp3 flac ogg opus wav aac ac3 dts) do (
  reg delete "HKCU\Software\Classes\.%%E\OpenWithProgids" /v mpvwsq.media /f >nul 2>&1
)
echo mpv WsQ wyrejestrowany.
pause
