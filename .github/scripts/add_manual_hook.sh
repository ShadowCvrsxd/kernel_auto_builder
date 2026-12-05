#!/bin/bash
set -euo pipefail

# Add manual hook to kernel/reboot.c for CONFIG_KSU_MANUAL_HOOK
# This is checked by Kbuild: grep -q "ksu_handle_sys_reboot" kernel/reboot.c

python3 << 'PYEOF'
with open('kernel/reboot.c', 'r') as f:
    content = f.read()

# Forward-declare the function inline - no fragile include path needed.
hook_code = '''

#ifdef CONFIG_KSU_MANUAL_HOOK
{
    extern int ksu_handle_sys_reboot(int magic1, int magic2, unsigned int cmd,
                                     void __user **arg);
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
