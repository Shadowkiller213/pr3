#!/usr/bin/env bash
set -u

PIDS=()

cleanup() {
    echo ""
    echo "[CLEANUP] Остановка фоновых процессов ROS 2 / Gazebo / RViz2..."
    for pid in "${PIDS[@]:-}"; do
        if [[ -n "$pid" ]] && kill -0 "$pid" 2>/dev/null; then
            kill -INT "$pid" 2>/dev/null || true
        fi
    done
    sleep 1
    pkill -TERM -f "ros2_book_tools|ros2 launch|rviz2|gz sim|parameter_bridge|robot_state_publisher|static_transform_publisher|tf2_echo" 2>/dev/null || true
    sleep 1
    pkill -KILL -f "gz sim|ruby.*gz|rviz2" 2>/dev/null || true
    echo "[CLEANUP] Готово."
}
trap cleanup EXIT INT TERM

source /opt/ros/jazzy/setup.bash
source ~/ros2_ws_p3/install/setup.bash

export RMW_IMPLEMENTATION=rmw_fastrtps_cpp
export ROS_DOMAIN_ID=42
export ROS_AUTOMATIC_DISCOVERY_RANGE=LOCALHOST
export GZ_PARTITION=pr3

hr() {
    echo ""
    echo "============================================================================"
    echo " $1"
    echo "============================================================================"
}

# ---------------------------------------------------------------------------
# 3.1. QoS, домен, ремаппинг
# ---------------------------------------------------------------------------
hr "Работа 3.1 — QoS (несовместимая / совместимая пары) и ремаппинг"

echo "--- [3.1a] Несовместимая пара: best_effort pub -> reliable sub (~4 с) ---"
ros2 run ros2_book_tools qos_publisher --ros-args -p reliability:=best_effort >/tmp/demo_p3_pub.log 2>&1 &
p_pub=$!; PIDS+=("$p_pub")
timeout 4 ros2 run ros2_book_tools qos_subscriber --ros-args -p reliability:=reliable 2>&1 || true
kill -INT "$p_pub" 2>/dev/null || true
wait "$p_pub" 2>/dev/null || true
echo "(Ожидаемо: 0 полученных сообщений из-за несовместимости QoS.)"

echo ""
echo "--- [3.1b] Совместимая пара: reliable pub -> reliable sub (~4 с) ---"
ros2 run ros2_book_tools qos_publisher --ros-args -p reliability:=reliable >/tmp/demo_p3_pub.log 2>&1 &
p_pub=$!; PIDS+=("$p_pub")
timeout 4 ros2 run ros2_book_tools qos_subscriber --ros-args -p reliability:=reliable 2>&1 || true
kill -INT "$p_pub" 2>/dev/null || true
wait "$p_pub" 2>/dev/null || true

echo ""
echo "--- [3.1c] Ремаппинг топика lesson/qos_demo -> lesson/qos_remapped (~4 с) ---"
ros2 run ros2_book_tools qos_publisher --ros-args -p reliability:=reliable -r lesson/qos_demo:=lesson/qos_remapped >/tmp/demo_p3_pub.log 2>&1 &
p_pub=$!; PIDS+=("$p_pub")
timeout 4 ros2 run ros2_book_tools qos_subscriber --ros-args -p reliability:=reliable -r lesson/qos_demo:=lesson/qos_remapped 2>&1 || true
kill -INT "$p_pub" 2>/dev/null || true
wait "$p_pub" 2>/dev/null || true

# ---------------------------------------------------------------------------
# 3.2. Измерение задержки timing_demo
# ---------------------------------------------------------------------------
hr "Работа 3.2 — Измерение задержки timing_demo"

echo "--- [3.2a] Без блокировки (block_seconds:=0.0, ~5 Гц, ~4 с) ---"
timeout 4 ros2 run ros2_book_tools timing_demo --ros-args -p block_seconds:=0.0 2>&1 || true

echo ""
echo "--- [3.2b] С блокировкой (block_seconds:=0.5, видна задержка в max_period_s, ~4 с) ---"
timeout 4 ros2 run ros2_book_tools timing_demo --ros-args -p block_seconds:=0.5 2>&1 || true

# ---------------------------------------------------------------------------
# 3.3. rosbag2 (MCAP) + pytest
# ---------------------------------------------------------------------------
hr "Работа 3.3 — rosbag2 (MCAP) и модульные тесты pytest"

rm -rf /tmp/demo_p3_bag
echo "--- [3.3a] Запись 5 с в /tmp/demo_p3_bag (формат mcap) ---"
ros2 run ros2_book_tools qos_publisher --ros-args -p reliability:=reliable >/tmp/demo_p3_pub.log 2>&1 &
p_pub=$!; PIDS+=("$p_pub")
sleep 0.5
timeout 5 ros2 bag record -s mcap -o /tmp/demo_p3_bag /lesson/qos_demo 2>&1 || true
kill -INT "$p_pub" 2>/dev/null || true
wait "$p_pub" 2>/dev/null || true

echo ""
echo "--- [3.3b] Информация о bag-файле ---"
ros2 bag info /tmp/demo_p3_bag 2>&1 || true

echo ""
echo "--- [3.3c] Воспроизведение bag-файла ---"
ros2 run ros2_book_tools qos_subscriber --ros-args -p reliability:=reliable >/tmp/demo_p3_sub.log 2>&1 &
p_sub=$!; PIDS+=("$p_sub")
sleep 0.5
ros2 bag play /tmp/demo_p3_bag 2>&1 || true
kill -INT "$p_sub" 2>/dev/null || true
wait "$p_sub" 2>/dev/null || true
echo "Принято подписчиком при воспроизведении:"
tail -n 6 /tmp/demo_p3_sub.log 2>/dev/null || true

echo ""
echo "--- [3.3d] Запуск pytest (test_math_tools.py + test_practical_math.py) ---"
pytest -q \
    ~/ros2_ws_p3/src/ros2_book_tools/test/test_math_tools.py \
    ~/ros2_ws_p3/src/ros2_book_tools/test/test_practical_math.py 2>&1 || true

# ---------------------------------------------------------------------------
# 3.4. Цепочка TF
# ---------------------------------------------------------------------------
hr "Работа 3.4 — Цепочка TF (lesson_world -> lesson_base -> lesson_sensor)"

ros2 run ros2_book_tools frame_broadcaster >/tmp/demo_p3_tf_b.log 2>&1 &
p_tfb=$!; PIDS+=("$p_tfb")
ros2 run tf2_ros static_transform_publisher \
    --x 0.2 --y 0.0 --z 0.1 --roll 0.0 --pitch 0.0 --yaw 0.0 \
    --frame-id lesson_base --child-frame-id lesson_sensor >/tmp/demo_p3_tf_s.log 2>&1 &
p_tfs=$!; PIDS+=("$p_tfs")
sleep 0.8

echo "--- [3.4a] Активная цепочка TF (4 с) ---"
timeout 4 ros2 run ros2_book_tools frame_listener 2>&1 || true

echo ""
echo "--- [3.4b] Остановка static_transform_publisher (показ разрыва TF, 3 с) ---"
kill -INT "$p_tfs" 2>/dev/null || true
wait "$p_tfs" 2>/dev/null || true
timeout 3 ros2 run ros2_book_tools frame_listener 2>&1 || true

kill -INT "$p_tfb" 2>/dev/null || true
wait "$p_tfb" 2>/dev/null || true

# ---------------------------------------------------------------------------
# 3.5. Проверка URDF/Xacro
# ---------------------------------------------------------------------------
hr "Работа 3.5 — Разворачивание URDF/Xacro (robot.urdf.xacro sim:=false)"

xacro ~/ros2_ws_p3/src/ros2_book_description/urdf/robot.urdf.xacro sim:=false > /tmp/demo_p3_robot.urdf
echo "Сгенерирован /tmp/demo_p3_robot.urdf ($(wc -l < /tmp/demo_p3_robot.urdf) строк)."
echo "Координаты колёс и лидара:"
grep -E -A 2 'name="(left_wheel_joint|right_wheel_joint|lidar_joint)"' /tmp/demo_p3_robot.urdf || true

# ---------------------------------------------------------------------------
# 3.6. Gazebo Harmonic + RViz2 с GUI
# ---------------------------------------------------------------------------
hr "Работа 3.6 — Симулятор Gazebo Harmonic + RViz2 (gui:=true rviz:=true)"

ros2 launch ros2_book_sim sim.launch.py gui:=true rviz:=true >/tmp/demo_p3_sim.log 2>&1 &
p_sim=$!; PIDS+=("$p_sim")

echo "Ожидание появления топиков /clock, /scan, /odom (до 30 с)..."
for i in $(seq 1 30); do
    topics=$(ros2 topic list 2>/dev/null || true)
    if echo "$topics" | grep -qx "/clock" && echo "$topics" | grep -qx "/scan" && echo "$topics" | grep -qx "/odom"; then
        echo "Топики готовы (за ${i} с)."
        break
    fi
    sleep 1
done

echo ""
echo "--- gz topic -l (фрагмент) ---"
gz topic -l 2>/dev/null | head -n 20 || true

echo ""
echo "--- ros2 topic hz /scan (кратко, 4 с) ---"
timeout 4 ros2 topic hz /scan 2>&1 || true

echo ""
echo "--- ros2 run tf2_ros tf2_echo odom lidar_link (2 с) ---"
timeout 2 ros2 run tf2_ros tf2_echo odom lidar_link 2>&1 || true

echo ""
echo "--- timing_demo с use_sim_time:=true (4 с) ---"
timeout 4 ros2 run ros2_book_tools timing_demo --ros-args -p use_sim_time:=true 2>&1 || true

hr "Демонстрация ПР № 3 завершена!"
echo "Gazebo Harmonic и RViz2 открыты для осмотра."
read -r -p "Нажмите Enter для их закрытия..." _