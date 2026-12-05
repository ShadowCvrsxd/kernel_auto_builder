#!/bin/bash
set -euo pipefail

# Add manual hooks to kernel/reboot.c for CONFIG_KSU_MANUAL_HOOK
# Kbuild checks: grep -q "ksu_handle_sys_reboot" kernel/reboot.c

python3 << 'PYEOF'
with open('kernel/reboot.c', 'r') as f:
    content = f.read()

# 1) Add no-op stub for ksu_handle_devpts.
# KernelSU-Next handles devpts via LSM hooks (no ksu_devpts_sid in this fork),
# but the kernel source's legacy CONFIG_KSU hooks in fs/devpts/inode.c and
# drivers/tty/pty.c still reference this symbol. No-op matches fork behaviour.
stub = '''

#ifdef CONFIG_KSU
/* ponytail: legacy KSU devpts hook - fork uses LSM, so this is a no-op. */
struct inode;
int ksu_handle_devpts(struct inode *inode) { return 0; }
#endif
'''

if 'int ksu_handle_devpts(' not in content:
    content = content.rstrip() + '\n' + stub

# 2) Add the sys_reboot manual hook after mutex_lock(&reboot_mutex);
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

print("Manual hooks added to kernel/reboot.c")
PYEOF
