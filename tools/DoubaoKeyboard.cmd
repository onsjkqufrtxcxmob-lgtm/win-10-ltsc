@echo off
title Doubao IME - Keyboard preferences
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -Command "$ErrorActionPreference='Stop'; $list=Get-WinUserLanguageList; $zh=$list | Where-Object { $_.LanguageTag -in @('zh-CN','zh-Hans-CN','zh-Hans') } | Select-Object -First 1; if($null -eq $zh) {exit 1}; $tip='0804:{9D2B2E2B-3C93-4D2F-9D35-6EEB85F0D2B0}{2B4D4B3A-4D4F-4C0A-8E66-7F771A2B9C10}'; if($zh.InputMethodTips -notcontains $tip){ $zh.InputMethodTips.Add($tip); Set-WinUserLanguageList -LanguageList $list -Force }"
