@echo off
setlocal
if exist "%USERPROFILE%\.jdks\printbox-17\bin\java.exe" set "JAVA_HOME=%USERPROFILE%\.jdks\printbox-17"
set "JAVACMD=java"
if defined JAVA_HOME set "JAVACMD=%JAVA_HOME%\bin\java.exe"
"%JAVACMD%" -classpath "%~dp0gradle\wrapper\gradle-wrapper.jar" org.gradle.wrapper.GradleWrapperMain %*
