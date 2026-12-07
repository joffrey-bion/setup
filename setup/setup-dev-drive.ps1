if (-not (Test-Path -LiteralPath 'D:\' -PathType Container)) {
    throw 'The D: drive is missing or inaccessible.'
}
$status = fsutil.exe devdrv query D:
if ($LASTEXITCODE -ne 0) {
    throw 'Could not query Dev Drive status for D:.'
}
if (-not ($status -match 'is a trusted developer volume|is formatted as a developer volume')) {
    throw 'D: is not a Windows Dev Drive.'
}

# Using -Force to make the script idempotent
mkdir -Force D:\projects
mkdir -Force D:\projects\jetbrains
mkdir -Force D:\projects\perso

mkdir -Force D:\packages
mkdir -Force D:\packages\cargo
mkdir -Force D:\packages\gradle
mkdir -Force D:\packages\konan
mkdir -Force D:\packages\maven
mkdir -Force D:\packages\npm
mkdir -Force D:\packages\yarn

setx /M CARGO_HOME "D:\packages\cargo"
setx /M GRADLE_USER_HOME "D:\packages\gradle"
setx /M KONAN_DATA_DIR "D:\packages\konan"
setx /M MAVEN_OPTS "-Dmaven.repo.local=D:\packages\maven"
setx /M npm_config_cache "D:\packages\npm"
setx /M YARN_CACHE_FOLDER "D:\packages\yarn"

mkdir -Force "$env:USERPROFILE\.m2"
@"
<settings xmlns="http://maven.apache.org/SETTINGS/1.0.0"
          xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance"
          xsi:schemaLocation="http://maven.apache.org/SETTINGS/1.0.0
                              http://maven.apache.org/xsd/settings-1.0.0.xsd">
    <localRepository>D:\packages\maven</localRepository>
</settings>
"@ | Set-Content -Path "$env:USERPROFILE\.m2\settings.xml" -Encoding UTF8
