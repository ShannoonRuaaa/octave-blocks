# Windows PowerShell worker. Each line is a kind and a base64 UTF-8 path.
# Never evaluate input as PowerShell or resolve wildcard paths.
$ErrorActionPreference = 'Stop'
$identity = [Security.Principal.WindowsIdentity]::GetCurrent()
$me = $identity.User.Value
$owners = @($me)
# Elevated Windows tokens can create files owned by Administrators.
if ($identity.Owner.Value -eq 'S-1-5-32-544') { $owners += $identity.Owner.Value }
$trusted = @($me, 'S-1-5-18', 'S-1-5-32-544')
$installer = 'S-1-5-80-956008885-3418522649-1831038044-1853292631-2271478464'
function Test-CachePath([string]$path, [bool]$file) {
    if ($path -notmatch '^[a-z]:[\\/]' -or $path.Substring(2).Contains(':')) { return $false }
    $node = if ($file) { [IO.FileInfo]::new($path) } else { [IO.DirectoryInfo]::new($path) }
    $leaf = $true
    while ($node) {
        if (!$node.Exists -or ($node.Attributes -band [IO.FileAttributes]::ReparsePoint)) { return $false }
        $bytes = $node.GetAccessControl().GetSecurityDescriptorBinaryForm()
        $sd = [Security.AccessControl.RawSecurityDescriptor]::new($bytes, 0)
        if ($null -eq $sd.DiscretionaryAcl) { return $false }
        if ($leaf) {
            if ($sd.Owner.Value -notin $owners) { return $false }
        } elseif ($sd.Owner.Value -notin $trusted -and $sd.Owner.Value -ne $installer) { return $false }

        # Generic write/all, delete, change permissions/owner, delete child.
        # At the leaf also forbid writing data, attributes and extended attributes.
        $mask = 0x500D0040
        if ($leaf) { $mask = $mask -bor 0x116 }
        foreach ($ace in $sd.DiscretionaryAcl) {
            if ($ace.AceFlags.HasFlag([Security.AccessControl.AceFlags]::InheritOnly)) { continue }
            if ($ace.AceQualifier -eq 'AccessDenied') { continue }
            if ($ace.AceQualifier -ne 'AccessAllowed') { return $false }
            $sid = $ace.SecurityIdentifier.Value
            if ($sid -in $trusted -or (!$leaf -and $sid -eq $installer)) { continue }
            if ($ace.AccessMask -band $mask) { return $false }
        }
        if ($file) { break } # The caller checks the folder separately.
        $leaf = $false
        $node = $node.Parent
    }
    return $true
}

while ($null -ne ($line = [Console]::ReadLine())) {
    try {
        $kind, $encoded = $line.Split(' ')
        $path = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($encoded))
        $ok = Test-CachePath $path ($kind -eq 'file')
    } catch {
        [Console]::Write('E')
        continue
    }
    # One byte per request. A nonblocking reader can split CR and LF.
    if ($ok) { [Console]::Write('Y') } else { [Console]::Write('N') }
}
