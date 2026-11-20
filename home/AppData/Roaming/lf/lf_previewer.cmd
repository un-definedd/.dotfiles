@echo off
for %%e in (.zip .tar .tgz .gz .bz2 .xz .7z .rar) do if /i "%~x1"=="%%e" (tar -tf "%~1" 2>nul && exit /b)
bat --color=always --style=plain --paging=never --line-range=:200 -- "%~1"
