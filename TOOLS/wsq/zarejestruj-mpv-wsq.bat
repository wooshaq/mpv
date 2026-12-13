@echo off
rem mpv WsQ - rejestracja w Windows jako osobnej aplikacji (tylko dla biezacego uzytkownika, bez admina).
rem Po rejestracji "mpv WsQ" pojawia sie w "Otworz za pomoca" i w Ustawienia > Aplikacje > Aplikacje domyslne.
setlocal
set "EXE=%~dp0mpv-wsq.exe"
if not exist "%EXE%" (
  echo Nie znaleziono %EXE%
  pause
  exit /b 1
)
set "APP=HKCU\Software\Classes\Applications\mpv-wsq.exe"
set "PROGID=HKCU\Software\Classes\mpvwsq.media"
set "CAPS=HKCU\Software\Clients\Media\mpv WsQ\Capabilities"

reg add "%APP%" /v FriendlyAppName /d "mpv WsQ" /f >nul
reg add "%APP%\DefaultIcon" /ve /d "\"%EXE%\",0" /f >nul
reg add "%APP%\shell\open" /v FriendlyAppName /d "mpv WsQ" /f >nul
reg add "%APP%\shell\open\command" /ve /d "\"%EXE%\" -- \"%%L\"" /f >nul

reg add "%PROGID%" /ve /d "Plik multimedialny (mpv WsQ)" /f >nul
reg add "%PROGID%\DefaultIcon" /ve /d "\"%EXE%\",0" /f >nul
reg add "%PROGID%\shell\open\command" /ve /d "\"%EXE%\" -- \"%%L\"" /f >nul

reg add "%CAPS%" /v ApplicationName /d "mpv WsQ" /f >nul
reg add "%CAPS%" /v ApplicationDescription /d "mpv WsQ - odtwarzacz wideo" /f >nul
reg add "HKCU\Software\RegisteredApplications" /v "mpv WsQ" /d "Software\Clients\Media\mpv WsQ\Capabilities" /f >nul

for %%E in (mkv mk3d mka mp4 m4v m4a mov avi wmv webm flv ts m2ts mts mpg mpeg vob ogv 3gp mp3 flac ogg opus wav aac ac3 dts) do (
  reg add "HKCU\Software\Classes\.%%E\OpenWithProgids" /v mpvwsq.media /t REG_NONE /f >nul
  reg add "%APP%\SupportedTypes" /v .%%E /d "" /f >nul
  reg add "%CAPS%\FileAssociations" /v .%%E /d mpvwsq.media /f >nul
)

echo mpv WsQ zarejestrowany: %EXE%
echo Za chwile otworza sie Aplikacje domyslne - wybierz "mpv WsQ" i ustaw go dla rozszerzen.
start "" "ms-settings:defaultapps?registeredAppUser=mpv%%20WsQ"
pause
