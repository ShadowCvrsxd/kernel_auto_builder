#!/bin/bash
set -euo pipefail

# Add manual hook to kernel/reboot.c for CONFIG_KSU_MANUAL_HOOK
# This is checked by Kbuild: grep -q "ksu_handle_sys_reboot" kernel/reboot.c

python3 << 'PYEOF'
with open('kernel/reboot.c', 'r') as f:
    content = f.read()

# First, add the include if not present - path relative to kernel/ is ../drivers/kernelsu/kernel/supercall/supercall.h
if '#include "../drivers/kernelsu/kernel/supercall/supercall.h"' not in content:
    import re
    content = re.sub(
        r'(#include <linux/reboot\.h>)',
        r'\1\n#include "../drivers/kernelsu/kernel/supercall/supercall.h"',
        content
    )

hook_code = '''

#ifdef CONFIG_KSU_MANUAL_HOOK
{
    void __user **karg = (void __user **)&arg;
    int ret = ksu_handle_sys_reboot(magic1, magic2, cmd, karg);
    if (ret != -ENOENT) {
        mutex_unlock(&reboot_mutex);
        return ret;
    }
}
#endif'''

import re
pattern = r'(SYSCALL_DEFINE4\(reboot[^}]*?mutex_lock\(&reboot_mutex\);)'
replacement = r'\1' + hook_code
new_content = re.sub(pattern, replacement, content, flags=re.DOTALL)

if new_content == content:
    new_content = content.replace(
        'mutex_lock(&reboot_mutex);\n\n\tswitch (cmd) {',
        'mutex_lock(&reboot_mutex);' + hook_code + '\n\n\tswitch (cmd) {'
    )

with open('kernel/reboot.c', 'w') as f:
    f.write(new_content)

print("Manual hook added to kernel/reboot.c")
PYEOF
