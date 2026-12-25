@echo off
chcp 65001 >nul
title Демонстрация Практической работы № 3 — Диагностика, TF, URDF и Gazebo Harmonic (ROS 2 Jazzy)

echo ============================================================================
echo  Демонстрация Практической работы № 3
echo  Диагностика, TF, URDF и Gazebo Harmonic (ROS 2 Jazzy)
echo ============================================================================
echo.

wsl -d Ubuntu-24.04 -u sssdan -- bash -lc "chmod +x ~/demo_pr3.sh && ~/demo_pr3.sh"

echo.
pause