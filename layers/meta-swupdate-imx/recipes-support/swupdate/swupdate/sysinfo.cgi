#!/bin/sh

echo "Content-type: text/html"
echo ""

cat << EOF
<html>
<head>
<title>System Information</title>
</head>
<body>
<h1>Device System Info</h1>
<p>Board: SRG093X</p>
<p>Version: $(cat /etc/version 2>/dev/null || echo "unknown")</p>
<p>MAC Address: $(cat /sys/class/net/eth0/address 2>/dev/null || echo "unknown")</p>
<p>Uptime: $(uptime | awk '{print $3,$4}' | sed 's/,//g')</p>
<p>Memory: $(free -h | grep Mem | awk '{print $3 "/" $2}')</p>
</body>
</html>
EOF