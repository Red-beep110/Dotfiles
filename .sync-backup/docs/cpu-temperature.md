# CPU temperature (hardware-dependent)

CPU temperature remains blocked on hosts that expose no thermal sensor. Do not add a fake value or a dummy sensor.

On a real AMD machine with `k10temp`, first verify:

```bash
sensors
grep -l '^k10temp$' /sys/class/hwmon/hwmon*/name
for d in /sys/class/hwmon/hwmon*; do
    [ "$(cat "$d/name" 2>/dev/null)" = k10temp ] || continue
    echo "$d"
    grep -H . "$d"/temp*_input "$d"/temp*_label 2>/dev/null
 done
```

If `k10temp` and `temp1_input` exist, use this native Waybar module:

```jsonc
"temperature": {
    "hwmon-by-name": "k10temp",
    "input-filename": "temp1_input",
    "format": "TEMP {temperatureC}°C",
    "interval": 2,
    "tooltip": false
}
```

Place it immediately left of CPU usage:

```jsonc
"modules-right": ["wireplumber", "tray", "temperature", "cpu", "memory"]
```

Add `#temperature` to the existing Waybar padding selector. Validate the actual sensor label before choosing `temp1_input`; some systems expose several temperature inputs and `temp1` may not be the desired CPU package temperature.

On the current QEMU VM, `sensors` reports `No sensors found!`, and loading `k10temp` creates no hwmon device. The module is therefore intentionally not enabled in the live configuration.
