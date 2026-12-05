#ifndef ProjectRoot
#define ProjectRoot "..\.."
#endif
#ifndef PayloadRoot
#define PayloadRoot ProjectRoot
#endif
#ifndef ReleaseOutput
#define ReleaseOutput "..\out"
#endif
#ifndef AppVersion
#define AppVersion "0.1.0-beta.6"
#endif
#define OutputBaseName "DualReflectorDesigner-" + AppVersion + "-Windows-x64-Setup"
#define ShortcutIconName "drd-icon-" + AppVersion + ".ico"
#define TestedOctaveVersion "10.3.0"
#define OctaveInstallerName "octave-10.3.0-w64-installer.exe"
#define OctaveInstallerUrl "https://ftp.gnu.org/gnu/octave/windows/octave-10.3.0-w64-installer.exe"
#define OctaveInstallerSha256 "3c0b035ca9961bfcb230a432afb2f76260b1cc79be1e566ccda31cf569328c34"

#ifdef ValidationBuild
#define UninstallableValue "no"
#define RegisterUninstaller "no"
#else
#define UninstallableValue "yes"
#define RegisterUninstaller "not IsLocalQualification"
#endif

[Setup]
AppId={{8EE78BA7-6F17-4D14-9EC6-2715B83BBA39}
AppName=Dual Reflector Designer
AppVersion={#AppVersion}
VersionInfoVersion=0.1.0.32
VersionInfoProductTextVersion={#AppVersion} rev. 32
AppVerName=Dual Reflector Designer {#AppVersion}
AppPublisher=Dual Reflector Designer project
DefaultDirName={localappdata}\Programs\Dual Reflector Designer
DefaultGroupName=Dual Reflector Designer
UninstallDisplayName=Dual Reflector Designer
UninstallDisplayIcon={app}\assets\{#ShortcutIconName}
Uninstallable={#UninstallableValue}
CreateUninstallRegKey={#RegisterUninstaller}
OutputDir={#ReleaseOutput}
OutputBaseFilename={#OutputBaseName}
SetupIconFile={#ProjectRoot}\assets\drd-icon.ico
WizardSmallImageFile={#ProjectRoot}\assets\drd-icon-256.png
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
UsePreviousTasks=no
UsePreviousLanguage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
CloseApplications=yes
RestartApplications=no
SetupLogging=yes
LicenseFile={#ProjectRoot}\LICENSE
MinVersion=10.0.17763

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"
Name: "german"; MessagesFile: "compiler:Languages\German.isl"

[CustomMessages]
english.DesktopGroup=Desktop shortcut
german.DesktopGroup=Desktop-Verknüpfung
english.DesktopTask=Create a desktop shortcut
german.DesktopTask=Desktop-Verknüpfung erstellen
english.NvidiaGroup=Optional acceleration
german.NvidiaGroup=Optionale Beschleunigung
english.NvidiaTask=Enable bundled NVIDIA CUDA acceleration (recommended for detected NVIDIA hardware)
german.NvidiaTask=Mitgelieferte NVIDIA-CUDA-Beschleunigung aktivieren (für erkannte NVIDIA-Hardware empfohlen)
english.RuntimePathsTitle=Calculation runtimes
german.RuntimePathsTitle=Berechnungsumgebungen
english.RuntimePathsSubtitle=Verify detected GNU Octave and MATLAB locations.
german.RuntimePathsSubtitle=Prüfen Sie die erkannten GNU-Octave- und MATLAB-Pfade.
english.RuntimePathsBody=The complete editable source code is always installed. Correct a path manually when automatic detection did not find your runtime. GNU Octave 9.2 or newer with Qt 6 is required; 10.3.0 is the primary tested release.
german.RuntimePathsBody=Der vollständige editierbare Quellcode wird immer installiert. Korrigieren Sie einen Pfad manuell, falls die automatische Erkennung Ihre Laufzeitumgebung nicht gefunden hat. GNU Octave 9.2 oder neuer mit Qt 6 ist erforderlich; 10.3.0 ist die primär getestete Version.
english.OctaveExecutable=GNU Octave executable (octave-gui.exe):
german.OctaveExecutable=GNU-Octave-Programmdatei (octave-gui.exe):
english.MatlabExecutable=MATLAB executable (matlab.exe):
german.MatlabExecutable=MATLAB-Programmdatei (matlab.exe):
english.ExecutableFilter=Executable files|*.exe|All files|*.*
german.ExecutableFilter=Programmdateien|*.exe|Alle Dateien|*.*
english.InvalidOctave=The selected GNU Octave installation is not supported. Select octave-gui.exe from GNU Octave 9.2 or newer with Qt 6, or clear the field.
german.InvalidOctave=Die ausgewählte GNU-Octave-Installation wird nicht unterstützt. Wählen Sie octave-gui.exe aus GNU Octave 9.2 oder neuer mit Qt 6 oder leeren Sie das Feld.
english.InvalidMatlab=Select a valid matlab.exe file or clear the field.
german.InvalidMatlab=Wählen Sie eine gültige matlab.exe oder leeren Sie das Feld.
english.MissingTitle=GNU Octave is not installed
german.MissingTitle=GNU Octave ist nicht installiert
english.MissingSubtitle=Choose how setup should continue.
german.MissingSubtitle=Wählen Sie, wie das Setup fortfahren soll.
english.MissingBody=No supported GNU Octave or MATLAB runtime was found. Setup can securely download the official GNU Octave 10.3.0 installer and verify its SHA-256 checksum. MATLAB is never downloaded or distributed by this project.
german.MissingBody=Es wurde keine unterstützte GNU-Octave- oder MATLAB-Laufzeitumgebung gefunden. Das Setup kann den offiziellen GNU-Octave-10.3.0-Installer sicher herunterladen und seine SHA-256-Prüfsumme prüfen. MATLAB wird von diesem Projekt niemals heruntergeladen oder verteilt.
english.InstallOctave=Download and install GNU Octave 10.3.0 (recommended)
german.InstallOctave=GNU Octave 10.3.0 herunterladen und installieren (empfohlen)
english.SourceOnly=Install source code only
german.SourceOnly=Nur den Quellcode installieren
english.RuntimeTitle=Default calculation runtime
german.RuntimeTitle=Standard-Berechnungsumgebung
english.RuntimeSubtitle=Both supported runtimes were detected.
german.RuntimeSubtitle=Beide unterstützten Laufzeitumgebungen wurden erkannt.
english.RuntimeBody=Choose which runtime the main shortcut should start. The complete source remains usable with both runtimes, and separate Start Menu shortcuts are created.
german.RuntimeBody=Wählen Sie, welche Laufzeitumgebung die Hauptverknüpfung starten soll. Der vollständige Quellcode bleibt mit beiden Laufzeitumgebungen nutzbar; zusätzlich werden getrennte Startmenü-Verknüpfungen erstellt.
english.RuntimeOctave=GNU Octave (recommended free runtime)
german.RuntimeOctave=GNU Octave (empfohlene freie Laufzeitumgebung)
english.RuntimeMatlab=MATLAB
german.RuntimeMatlab=MATLAB
english.BenchmarkTitle=Hardware qualification
german.BenchmarkTitle=Hardware-Qualifizierung
english.BenchmarkSubtitle=Choose the installation benchmark depth.
german.BenchmarkSubtitle=Wählen Sie die Tiefe des Installations-Benchmarks.
english.BenchmarkBody=Setup first verifies numerical correctness. It then measures supported calculation modes and stores the fastest passing mode. The three numbers below mean sources / observation points / far-field points. Times are estimates; a running measurement is always allowed to finish. Physics, equations and tolerances are never changed.
german.BenchmarkBody=Das Setup prüft zuerst die numerische Korrektheit. Danach misst es unterstützte Berechnungsmethoden und speichert die schnellste bestandene Methode. Die drei Zahlen unten bedeuten Quellen / Beobachtungspunkte / Fernfeldpunkte. Die Zeiten sind Schätzungen; eine laufende Messung wird stets beendet. Physik, Gleichungen und Toleranzen werden nie verändert.
english.BenchmarkQuick=Quick: usually 1-3 min (2,400 / 800 / 10,000)
german.BenchmarkQuick=Kurz: meist 1-3 Min. (2.400 / 800 / 10.000)
english.BenchmarkStandard=Standard: up to about 10 min (4,800 / 1,600 / 20,000)
german.BenchmarkStandard=Standard: bis etwa 10 Min. (4.800 / 1.600 / 20.000)
english.BenchmarkExtended=Extended: up to about 60 min (9,600 / 3,200 / 40,000)
german.BenchmarkExtended=Ausführlich: bis etwa 60 Min. (9.600 / 3.200 / 40.000)
english.BenchmarkSkip=Capability check only: usually under 1 min (no speed measurement)
german.BenchmarkSkip=Nur Funktionsprüfung: meist unter 1 Min. (keine Geschwindigkeitsmessung)
english.NvidiaLicenseTitle=NVIDIA license confirmation
german.NvidiaLicenseTitle=NVIDIA-Lizenzbestätigung
english.NvidiaLicenseSubtitle=Confirm the separate terms for optional NVIDIA components.
german.NvidiaLicenseSubtitle=Bestätigen Sie die gesonderten Bedingungen für optionale NVIDIA-Komponenten.
english.NvidiaLicenseBody=DRD bundles only NVIDIA CUDA runtime components that NVIDIA identifies as redistributable application components. No NVIDIA display driver is bundled or silently installed. Review NVIDIA_RUNTIME_CONSENT.txt and the included CUDA Toolkit EULA before continuing.
german.NvidiaLicenseBody=DRD liefert nur NVIDIA-CUDA-Laufzeitkomponenten mit, die NVIDIA als weiterverteilbare Anwendungskomponenten ausweist. Ein NVIDIA-Grafiktreiber wird weder mitgeliefert noch still installiert. Lesen Sie NVIDIA_RUNTIME_CONSENT.txt und die mitgelieferte CUDA-Toolkit-EULA, bevor Sie fortfahren.
english.NvidiaLicenseAccept=I have read and accept the NVIDIA CUDA Toolkit EULA.
german.NvidiaLicenseAccept=Ich habe die NVIDIA-CUDA-Toolkit-EULA gelesen und akzeptiere sie.
english.NvidiaLicenseRequired=Accept the NVIDIA CUDA Toolkit EULA, or go back and deselect NVIDIA acceleration. Without it, GPU acceleration is unavailable and calculations can be substantially slower.
german.NvidiaLicenseRequired=Akzeptieren Sie die NVIDIA-CUDA-Toolkit-EULA oder gehen Sie zurück und deaktivieren Sie die NVIDIA-Beschleunigung. Ohne Zustimmung ist keine GPU-Beschleunigung verfügbar; Berechnungen können erheblich langsamer sein.
english.DownloadTitle=Downloading GNU Octave 10.3.0
german.DownloadTitle=GNU Octave 10.3.0 wird heruntergeladen
english.DownloadSubtitle=The official installer is downloaded from ftp.gnu.org and its SHA-256 checksum is verified.
german.DownloadSubtitle=Der offizielle Installer wird von ftp.gnu.org heruntergeladen und seine SHA-256-Prüfsumme wird geprüft.
english.DownloadFailed=GNU Octave could not be downloaded or verified: %1
german.DownloadFailed=GNU Octave konnte nicht heruntergeladen oder geprüft werden: %1
english.OctaveInstallFailed=GNU Octave setup did not complete successfully. You may run DRD Setup again after installing GNU Octave manually.
german.OctaveInstallFailed=Das GNU-Octave-Setup wurde nicht erfolgreich abgeschlossen. Sie können DRD Setup erneut starten, nachdem Sie GNU Octave manuell installiert haben.
english.StatusNvidia=Installing and verifying optional NVIDIA runtime components...
german.StatusNvidia=Optionale NVIDIA-Laufzeitkomponenten werden installiert und geprüft...
english.NvidiaFailed=The optional NVIDIA runtime could not be enabled. Validated CPU calculation modes remain available. Details are in the installation diagnostics.
german.NvidiaFailed=Die optionale NVIDIA-Laufzeit konnte nicht aktiviert werden. Validierte CPU-Berechnungsarten bleiben verfügbar. Details stehen in der Installationsdiagnose.
english.StatusRuntime=Qualifying calculation runtimes and selecting a safe default...
german.StatusRuntime=Berechnungsumgebungen werden qualifiziert und eine sichere Voreinstellung wird gewählt...
english.StatusElapsed=Elapsed: %1
german.StatusElapsed=Vergangen: %1
english.ValidationStartFailed=Runtime qualification could not be started. The source code remains installed.
german.ValidationStartFailed=Die Laufzeitqualifizierung konnte nicht gestartet werden. Der Quellcode bleibt installiert.
english.ValidationFailed=No selected runtime passed qualification. The source code remains installed. Review the report under LocalAppData\DualReflectorDesigner\diagnostics.
german.ValidationFailed=Keine ausgewählte Laufzeitumgebung hat die Qualifizierung bestanden. Der Quellcode bleibt installiert. Prüfen Sie den Bericht unter LocalAppData\DualReflectorDesigner\diagnostics.
english.LaunchProgram=Launch Dual Reflector Designer
german.LaunchProgram=Dual Reflector Designer starten

[Tasks]
Name: "desktopicon"; Description: "{cm:DesktopTask}"; GroupDescription: "{cm:DesktopGroup}"; Check: not IsLocalQualification
Name: "nvidiaacceleration"; Description: "{cm:NvidiaTask}"; GroupDescription: "{cm:NvidiaGroup}"; Check: ShouldOfferNvidia

[Files]
Source: "{#PayloadRoot}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "{#PayloadRoot}\assets\drd-icon.ico"; DestDir: "{app}\assets"; DestName: "{#ShortcutIconName}"; Flags: ignoreversion

#ifndef ValidationBuild
[Icons]
Name: "{group}\Dual Reflector Designer"; Filename: "{app}\Start Dual Reflector Designer.cmd"; WorkingDir: "{app}"; IconFilename: "{app}\assets\{#ShortcutIconName}"; Check: not IsLocalQualification
Name: "{group}\Dual Reflector Designer - GNU Octave"; Filename: "{app}\Start Dual Reflector Designer.cmd"; Parameters: "-Runtime octave"; WorkingDir: "{app}"; IconFilename: "{app}\assets\{#ShortcutIconName}"; Check: not IsLocalQualification and HasOctaveSelection
Name: "{group}\Dual Reflector Designer - MATLAB"; Filename: "{app}\Start Dual Reflector Designer.cmd"; Parameters: "-Runtime matlab"; WorkingDir: "{app}"; IconFilename: "{app}\assets\{#ShortcutIconName}"; Check: not IsLocalQualification and HasMatlabSelection
Name: "{autodesktop}\Dual Reflector Designer"; Filename: "{app}\Start Dual Reflector Designer.cmd"; WorkingDir: "{app}"; IconFilename: "{app}\assets\{#ShortcutIconName}"; Tasks: desktopicon
Name: "{group}\Uninstall Dual Reflector Designer"; Filename: "{uninstallexe}"; IconFilename: "{app}\assets\{#ShortcutIconName}"; Check: not IsLocalQualification
; Do not use {group} for an isolated install: a previous registration can select the user's real group.
Name: "{userprograms}\Dual Reflector Designer - Local Qualification\Dual Reflector Designer"; Filename: "{app}\Start Dual Reflector Designer.cmd"; Parameters: "{code:LauncherArguments}"; WorkingDir: "{app}"; IconFilename: "{app}\assets\{#ShortcutIconName}"; Check: IsLocalQualification
Name: "{userprograms}\Dual Reflector Designer - Local Qualification\Dual Reflector Designer - GNU Octave"; Filename: "{app}\Start Dual Reflector Designer.cmd"; Parameters: "{code:LauncherArguments|octave}"; WorkingDir: "{app}"; IconFilename: "{app}\assets\{#ShortcutIconName}"; Check: IsLocalQualification and HasOctaveSelection
Name: "{userprograms}\Dual Reflector Designer - Local Qualification\Dual Reflector Designer - MATLAB"; Filename: "{app}\Start Dual Reflector Designer.cmd"; Parameters: "{code:LauncherArguments|matlab}"; WorkingDir: "{app}"; IconFilename: "{app}\assets\{#ShortcutIconName}"; Check: IsLocalQualification and HasMatlabSelection
Name: "{userprograms}\Dual Reflector Designer - Local Qualification\Uninstall Dual Reflector Designer"; Filename: "{uninstallexe}"; IconFilename: "{app}\assets\{#ShortcutIconName}"; Check: IsLocalQualification

[Run]
Filename: "{app}\Start Dual Reflector Designer.cmd"; Description: "{cm:LaunchProgram}"; WorkingDir: "{app}"; Flags: nowait postinstall skipifsilent; Check: HasAnyRuntime
#endif

[UninstallDelete]
Type: filesandordirs; Name: "{app}\runtime\nvidia"

[Code]
var
  RuntimePathsPage: TInputFileWizardPage;
  MissingRuntimePage: TInputOptionWizardPage;
  RuntimePage: TInputOptionWizardPage;
  BenchmarkPage: TInputOptionWizardPage;
  NvidiaLicensePage: TInputOptionWizardPage;
  DownloadPage: TDownloadWizardPage;
  DetectedOctave: String;
  DetectedMatlab: String;
  RequestedMode: String;
  PreferredRuntimeOverride: String;

function CommandLineValue(const Name: String): String;
begin
  Result := ExpandConstant('{param:' + Name + '|}');
end;

function IsLocalQualification: Boolean;
begin
  Result := CommandLineValue('QUALIFICATION') = '1';
end;

function LauncherArguments(Runtime: String): String;
begin
  Result := '';
  if Runtime <> '' then Result := '-Runtime ' + Runtime;
  if IsLocalQualification then Result := Trim(Result +
    ' -ConfigPathOverride "' + CommandLineValue('CONFIGPATH') + '"');
end;

function InitializeSetup: Boolean;
var
  Target, Config: String;
begin
  Result := True;
  if not IsLocalQualification then exit;
  Target := CommandLineValue('DIR');
  Config := CommandLineValue('CONFIGPATH');
  { Keep the real user's registration, profile and shortcuts intact. }
  Result := WizardSilent and (Copy(Target, 2, 2) = ':\') and
    (Copy(Config, 2, 2) = ':\') and not DirExists(Target) and
    not FileExists(Target) and not FileExists(Config) and
    (CommandLineValue('GROUP') = 'Dual Reflector Designer - Local Qualification') and
    not DirExists(ExpandConstant('{userprograms}\Dual Reflector Designer - Local Qualification'));
  if not Result then Log('Local qualification requires a fresh directory, profile, and dedicated Start menu group.');
end;

function IsFalseParameter(const Name: String): Boolean;
var
  Value: String;
begin
  Value := Lowercase(CommandLineValue(Name));
  Result := (Value = '0') or (Value = 'false') or (Value = 'no');
end;

function IsValidOctaveExecutable(const FileName: String): Boolean;
var
  BinDir: String;
begin
  BinDir := ExtractFileDir(FileName);
  Result := FileExists(FileName) and
    (CompareText(ExtractFileName(FileName), 'octave-gui.exe') = 0) and
    FileExists(AddBackslash(BinDir) + 'octave-cli.exe') and
    FileExists(AddBackslash(BinDir) + 'Qt6Core.dll');
end;

function IsValidMatlabExecutable(const FileName: String): Boolean;
begin
  Result := FileExists(FileName) and
    (CompareText(ExtractFileName(FileName), 'matlab.exe') = 0);
end;

function FindNewestDirectoryExecutable(const RootPath, Prefix,
  RelativeExecutable: String): String;
var
  FindRec: TFindRec;
  Candidate: String;
begin
  Result := '';
  if FindFirst(AddBackslash(RootPath) + Prefix + '*', FindRec) then
  begin
    try
      repeat
        if (FindRec.Attributes and FILE_ATTRIBUTE_DIRECTORY) <> 0 then
        begin
          Candidate := AddBackslash(RootPath) + FindRec.Name + '\' +
            RelativeExecutable;
          if FileExists(Candidate) and
             ((Result = '') or (CompareText(Candidate, Result) > 0)) then
            Result := Candidate;
        end;
      until not FindNext(FindRec);
    finally
      FindClose(FindRec);
    end;
  end;
end;

function FindOctave: String;
var
  Candidate: String;
begin
  Candidate := ExpandConstant(
    '{pf}\GNU Octave\Octave-{#TestedOctaveVersion}\mingw64\bin\octave-gui.exe');
  if IsValidOctaveExecutable(Candidate) then
  begin
    Result := Candidate;
    exit;
  end;
  Candidate := ExpandConstant(
    '{pf}\GNU Octave\Octave-11.3.0\mingw64\bin\octave-gui.exe');
  if IsValidOctaveExecutable(Candidate) then
  begin
    Result := Candidate;
    exit;
  end;
  Candidate := FindNewestDirectoryExecutable(
    ExpandConstant('{pf}\GNU Octave'), 'Octave-',
    'mingw64\bin\octave-gui.exe');
  if IsValidOctaveExecutable(Candidate) then
    Result := Candidate
  else
    Result := '';
end;

function FindMatlab: String;
var
  Names: TArrayOfString;
  Index: Integer;
  RootPath: String;
  Candidate: String;
begin
  Result := FindNewestDirectoryExecutable(
    ExpandConstant('{pf}\MATLAB'), 'R', 'bin\matlab.exe');
  if IsValidMatlabExecutable(Result) then
    exit;
  Result := '';
  if RegGetSubkeyNames(HKLM64, 'SOFTWARE\MathWorks\MATLAB', Names) then
  begin
    for Index := 0 to GetArrayLength(Names) - 1 do
    begin
      if RegQueryStringValue(HKLM64,
          'SOFTWARE\MathWorks\MATLAB\' + Names[Index],
          'MATLABROOT', RootPath) then
      begin
        Candidate := AddBackslash(RootPath) + 'bin\matlab.exe';
        if IsValidMatlabExecutable(Candidate) and
           ((Result = '') or (CompareText(Candidate, Result) > 0)) then
          Result := Candidate;
      end;
    end;
  end;
end;

function HasNvidiaDriver: Boolean;
begin
  Result := FileExists(ExpandConstant('{sys}\nvcuda.dll')) or
    FileExists(ExpandConstant('{sys}\nvidia-smi.exe'));
end;

function ShouldOfferNvidia: Boolean;
begin
  Result := HasNvidiaDriver and not IsFalseParameter('NVIDIA');
end;

procedure InitializeWizard;
begin
  DetectedOctave := CommandLineValue('OCTAVEPATH');
  if not IsValidOctaveExecutable(DetectedOctave) then
    DetectedOctave := FindOctave;
  DetectedMatlab := CommandLineValue('MATLABPATH');
  if not IsValidMatlabExecutable(DetectedMatlab) then
    DetectedMatlab := FindMatlab;
  RequestedMode := Lowercase(CommandLineValue('RUNTIMEMODE'));
  PreferredRuntimeOverride := Lowercase(CommandLineValue('PREFERREDRUNTIME'));

  RuntimePathsPage := CreateInputFilePage(wpSelectDir,
    CustomMessage('RuntimePathsTitle'),
    CustomMessage('RuntimePathsSubtitle'),
    CustomMessage('RuntimePathsBody'));
  RuntimePathsPage.Add(CustomMessage('OctaveExecutable'),
    CustomMessage('ExecutableFilter'), '.exe');
  RuntimePathsPage.Add(CustomMessage('MatlabExecutable'),
    CustomMessage('ExecutableFilter'), '.exe');
  RuntimePathsPage.Values[0] := DetectedOctave;
  RuntimePathsPage.Values[1] := DetectedMatlab;

  MissingRuntimePage := CreateInputOptionPage(RuntimePathsPage.ID,
    CustomMessage('MissingTitle'), CustomMessage('MissingSubtitle'),
    CustomMessage('MissingBody'), True, False);
  MissingRuntimePage.Add(CustomMessage('InstallOctave'));
  MissingRuntimePage.Add(CustomMessage('SourceOnly'));
  MissingRuntimePage.SelectedValueIndex := 0;

  RuntimePage := CreateInputOptionPage(MissingRuntimePage.ID,
    CustomMessage('RuntimeTitle'), CustomMessage('RuntimeSubtitle'),
    CustomMessage('RuntimeBody'), True, False);
  RuntimePage.Add(CustomMessage('RuntimeOctave'));
  RuntimePage.Add(CustomMessage('RuntimeMatlab'));
  if (RequestedMode = 'matlab') or
     (PreferredRuntimeOverride = 'matlab') then
    RuntimePage.SelectedValueIndex := 1
  else
    RuntimePage.SelectedValueIndex := 0;

  BenchmarkPage := CreateInputOptionPage(RuntimePage.ID,
    CustomMessage('BenchmarkTitle'), CustomMessage('BenchmarkSubtitle'),
    CustomMessage('BenchmarkBody'), True, False);
  BenchmarkPage.Add(CustomMessage('BenchmarkQuick'));
  BenchmarkPage.Add(CustomMessage('BenchmarkStandard'));
  BenchmarkPage.Add(CustomMessage('BenchmarkExtended'));
  BenchmarkPage.Add(CustomMessage('BenchmarkSkip'));
  BenchmarkPage.SelectedValueIndex := 0;

  NvidiaLicensePage := CreateInputOptionPage(wpSelectTasks,
    CustomMessage('NvidiaLicenseTitle'),
    CustomMessage('NvidiaLicenseSubtitle'),
    CustomMessage('NvidiaLicenseBody'), False, True);
  NvidiaLicensePage.Add(CustomMessage('NvidiaLicenseAccept'));
  NvidiaLicensePage.Values[0] := False;
end;

function HasOctavePath: Boolean;
begin
  Result := IsValidOctaveExecutable(RuntimePathsPage.Values[0]);
end;

function HasMatlabPath: Boolean;
begin
  Result := IsValidMatlabExecutable(RuntimePathsPage.Values[1]);
end;

function WantsOctaveInstall: Boolean;
begin
  Result := (not HasOctavePath) and (not HasMatlabPath) and
    (MissingRuntimePage.SelectedValueIndex = 0) and
    (RequestedMode <> 'none');
end;

function SelectedRuntimeMode: String;
begin
  if RequestedMode = 'none' then
    Result := 'none'
  else if (RequestedMode = 'octave') and HasOctavePath then
    Result := 'octave'
  else if (RequestedMode = 'matlab') and HasMatlabPath then
    Result := 'matlab'
  else if (RequestedMode = 'both') and HasOctavePath and HasMatlabPath then
    Result := 'both'
  else if HasOctavePath and HasMatlabPath then
    Result := 'both'
  else if HasOctavePath then
    Result := 'octave'
  else if HasMatlabPath then
    Result := 'matlab'
  else
    Result := 'none';
end;

function PreferredRuntime: String;
begin
  if (PreferredRuntimeOverride = 'octave') and HasOctavePath then
    Result := 'octave'
  else if (PreferredRuntimeOverride = 'matlab') and HasMatlabPath then
    Result := 'matlab'
  else if SelectedRuntimeMode = 'octave' then
    Result := 'octave'
  else if SelectedRuntimeMode = 'matlab' then
    Result := 'matlab'
  else if SelectedRuntimeMode = 'both' then
  begin
    if RuntimePage.SelectedValueIndex = 1 then
      Result := 'matlab'
    else
      Result := 'octave';
  end
  else
    Result := 'auto';
end;

function HasOctaveSelection: Boolean;
begin
  Result := HasOctavePath and
    ((SelectedRuntimeMode = 'octave') or (SelectedRuntimeMode = 'both'));
end;

function HasMatlabSelection: Boolean;
begin
  Result := HasMatlabPath and
    ((SelectedRuntimeMode = 'matlab') or (SelectedRuntimeMode = 'both'));
end;

function HasAnyRuntime: Boolean;
begin
  Result := HasOctaveSelection or HasMatlabSelection;
end;

function BenchmarkProfile: String;
var
  OverrideValue: String;
begin
  OverrideValue := Lowercase(CommandLineValue('BENCHMARK'));
  if (OverrideValue = 'skip') or (OverrideValue = 'quick') or
     (OverrideValue = 'standard') or (OverrideValue = 'extended') then
    Result := OverrideValue
  else if BenchmarkPage.SelectedValueIndex = 1 then
    Result := 'standard'
  else if BenchmarkPage.SelectedValueIndex = 2 then
    Result := 'extended'
  else if BenchmarkPage.SelectedValueIndex = 3 then
    Result := 'skip'
  else
    Result := 'quick';
end;

function ShouldSkipPage(PageID: Integer): Boolean;
begin
  Result := False;
  if PageID = RuntimePathsPage.ID then
    Result := WizardSilent
  else if PageID = MissingRuntimePage.ID then
    Result := HasOctavePath or HasMatlabPath or WizardSilent or
      (RequestedMode = 'none')
  else if PageID = RuntimePage.ID then
    Result := not (HasOctavePath and HasMatlabPath) or WizardSilent
  else if PageID = BenchmarkPage.ID then
    Result := (SelectedRuntimeMode = 'none') or WizardSilent
  else if PageID = NvidiaLicensePage.ID then
    Result := not WizardIsTaskSelected('nvidiaacceleration');
end;

function NextButtonClick(CurPageID: Integer): Boolean;
begin
  Result := True;
  if CurPageID = RuntimePathsPage.ID then
  begin
    if (RuntimePathsPage.Values[0] <> '') and
       not IsValidOctaveExecutable(RuntimePathsPage.Values[0]) then
    begin
      MsgBox(CustomMessage('InvalidOctave'), mbError, MB_OK);
      Result := False;
      exit;
    end;
    if (RuntimePathsPage.Values[1] <> '') and
       not IsValidMatlabExecutable(RuntimePathsPage.Values[1]) then
    begin
      MsgBox(CustomMessage('InvalidMatlab'), mbError, MB_OK);
      Result := False;
      exit;
    end;
  end;
  if (CurPageID = NvidiaLicensePage.ID) and
     (not WizardSilent) and
     (not NvidiaLicensePage.Values[0]) then
  begin
    MsgBox(CustomMessage('NvidiaLicenseRequired'), mbInformation, MB_OK);
    Result := False;
  end;
end;

function NvidiaLicenseAccepted: Boolean;
begin
  if WizardSilent then
    Result := CompareText(CommandLineValue('ACCEPTNVIDIA'), '1') = 0
  else
    Result := NvidiaLicensePage.Values[0];
end;

function InstallTestedOctave: String;
var
  InstallerPath: String;
  ResultCode: Integer;
  Parameters: String;
begin
  Result := '';
  DownloadPage := CreateDownloadPage(CustomMessage('DownloadTitle'),
    CustomMessage('DownloadSubtitle'), nil);
  DownloadPage.Clear;
  DownloadPage.Add('{#OctaveInstallerUrl}', '{#OctaveInstallerName}',
    '{#OctaveInstallerSha256}');
  DownloadPage.Show;
  try
    try
      DownloadPage.Download;
      InstallerPath := ExpandConstant('{tmp}\{#OctaveInstallerName}');
    except
      Result := FmtMessage(CustomMessage('DownloadFailed'), [GetExceptionMessage]);
      exit;
    end;
  finally
    DownloadPage.Hide;
  end;

  if WizardSilent then
    Parameters := '/S'
  else
    Parameters := '';
  if (not Exec(InstallerPath, Parameters, '', SW_SHOW,
      ewWaitUntilTerminated, ResultCode)) or (ResultCode <> 0) then
  begin
    Result := CustomMessage('OctaveInstallFailed');
    exit;
  end;
  DetectedOctave := FindOctave;
  RuntimePathsPage.Values[0] := DetectedOctave;
  if not HasOctavePath then
    Result := CustomMessage('OctaveInstallFailed');
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
begin
  Result := '';
  if WantsOctaveInstall then
    Result := InstallTestedOctave;
end;

function QuotePowerShell(const Value: String): String;
begin
  Result := '"' + Value + '"';
end;

function ConfigureParameters(const StatusPath, CompletionPath: String): String;
var
  ConfigPath: String;
begin
  Result :=
    '-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass ' +
    '-File ' + QuotePowerShell(
      ExpandConstant('{app}\tools\Invoke-DRDInstallationTask.ps1')) +
    ' -ConfigurationScript ' + QuotePowerShell(
      ExpandConstant('{app}\tools\Configure-DRDInstallation.ps1')) +
    ' -InstallRoot ' + QuotePowerShell(ExpandConstant('{app}')) +
    ' -RuntimeMode ' + SelectedRuntimeMode +
    ' -PreferredRuntime ' + PreferredRuntime +
    ' -BenchmarkProfile ' + BenchmarkProfile +
    ' -StatusPath ' + QuotePowerShell(StatusPath) +
    ' -CompletionPath ' + QuotePowerShell(CompletionPath) +
    ' -StatusLanguage ' + ActiveLanguage;
  if HasOctavePath then
    Result := Result + ' -OctaveExecutable ' +
      QuotePowerShell(RuntimePathsPage.Values[0]);
  if HasMatlabPath then
    Result := Result + ' -MatlabExecutable ' +
      QuotePowerShell(RuntimePathsPage.Values[1]);
  ConfigPath := CommandLineValue('CONFIGPATH');
  if ConfigPath <> '' then
    Result := Result + ' -ConfigPathOverride ' + QuotePowerShell(ConfigPath);
end;

function FormatElapsed(const ElapsedSeconds: Integer): String;
begin
  Result := Format('%d:%2.2d', [ElapsedSeconds div 60,
    ElapsedSeconds mod 60]);
end;

function RunRuntimeQualification(const PowerShellPath: String): Integer;
var
  StatusPath: String;
  CompletionPath: String;
  StatusText: AnsiString;
  CompletionText: AnsiString;
  DisplayText: String;
  ProcessResult: Integer;
  ElapsedPolls: Integer;
  ElapsedSeconds: Integer;
  ProgressPosition: Integer;
begin
  Result := -1;
  StatusPath := ExpandConstant('{tmp}\drd-install-status.txt');
  CompletionPath := ExpandConstant('{tmp}\drd-install-complete.txt');
  DeleteFile(StatusPath);
  DeleteFile(CompletionPath);

  if not Exec(PowerShellPath,
      ConfigureParameters(StatusPath, CompletionPath),
      ExpandConstant('{app}'), SW_HIDE, ewNoWait, ProcessResult) then
    exit;

  ElapsedPolls := 0;
  ProgressPosition := 12;
  WizardForm.ProgressGauge.Position := ProgressPosition;

  while not FileExists(CompletionPath) do
  begin
    ElapsedSeconds := ElapsedPolls div 5;
    DisplayText := CustomMessage('StatusRuntime');
    if LoadStringFromFile(StatusPath, StatusText) and
       (Trim(String(StatusText)) <> '') then
      DisplayText := Trim(String(StatusText));
    WizardForm.StatusLabel.Caption := DisplayText + '  ' +
      FmtMessage(CustomMessage('StatusElapsed'), [FormatElapsed(ElapsedSeconds)]);

    { Qualification duration depends on the target hardware. Advance only
      forwards, slowly, and reserve the final portion for completion. }
    if (ElapsedPolls mod 5 = 0) and (ProgressPosition < 92) then
      ProgressPosition := ProgressPosition + 1;
    WizardForm.ProgressGauge.Position := ProgressPosition;
    WizardForm.Refresh;
    Sleep(200);
    ElapsedPolls := ElapsedPolls + 1;

    if ElapsedSeconds > 14400 then
    begin
      Log('Runtime qualification exceeded the four-hour safety limit.');
      exit;
    end;
  end;

  if LoadStringFromFile(CompletionPath, CompletionText) then
    Result := StrToIntDef(Trim(String(CompletionText)), 1)
  else
    Result := 1;
  WizardForm.ProgressGauge.Position := 100;
  DeleteFile(StatusPath);
  DeleteFile(CompletionPath);
end;

procedure CurStepChanged(CurStep: TSetupStep);
var
  ResultCode: Integer;
  PowerShellPath: String;
  Parameters: String;
begin
  if CurStep <> ssPostInstall then
    exit;
  PowerShellPath := ExpandConstant(
    '{sys}\WindowsPowerShell\v1.0\powershell.exe');

  if WizardIsTaskSelected('nvidiaacceleration') and
     NvidiaLicenseAccepted then
  begin
    WizardForm.StatusLabel.Caption := CustomMessage('StatusNvidia');
    Parameters :=
      '-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass ' +
      '-File ' + QuotePowerShell(ExpandConstant(
        '{app}\tools\Install-DRDNvidiaRuntime.ps1')) +
      ' -InstallRoot ' + QuotePowerShell(ExpandConstant('{app}')) +
      ' -AcceptNvidiaLicense -OfflineBundleRoot ' +
      QuotePowerShell(ExpandConstant(
        '{app}\runtime\nvidia\windows-x64'));
    if (not Exec(PowerShellPath, Parameters, ExpandConstant('{app}'),
        SW_HIDE, ewWaitUntilTerminated, ResultCode)) or
        (ResultCode <> 0) then
    begin
      if WizardSilent then
        Log(CustomMessage('NvidiaFailed'))
      else
        MsgBox(CustomMessage('NvidiaFailed'), mbInformation, MB_OK);
    end;
  end;

  WizardForm.StatusLabel.Caption := CustomMessage('StatusRuntime');
  ResultCode := RunRuntimeQualification(PowerShellPath);
  if ResultCode < 0 then
  begin
    if WizardSilent then
      Log(CustomMessage('ValidationStartFailed'))
    else
      MsgBox(CustomMessage('ValidationStartFailed'), mbError, MB_OK);
    exit;
  end;
  if ResultCode <> 0 then
  begin
    if WizardSilent then
      Log(CustomMessage('ValidationFailed'))
    else
      MsgBox(CustomMessage('ValidationFailed'), mbError, MB_OK);
  end;
end;
