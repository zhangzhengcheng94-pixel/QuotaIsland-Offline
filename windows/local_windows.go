package main

import (
	"path/filepath"
	"strings"
	"syscall"
	"unsafe"
)

var driveType = syscall.NewLazyDLL("kernel32.dll").NewProc("GetDriveTypeW")

func localPath(p string) bool {
	if !filepath.IsAbs(p) || len(filepath.VolumeName(p)) != 2 || strings.Contains(p[2:], ":") {
		return false
	}
	root := p[:3]
	ptr, e := syscall.UTF16PtrFromString(root)
	if e != nil {
		return false
	}
	t, _, _ := driveType.Call(uintptr(unsafe.Pointer(ptr)))
	if t != 3 {
		return false
	}
	for p != root {
		ptr, e = syscall.UTF16PtrFromString(p)
		if e != nil {
			return false
		}
		attrs, e := syscall.GetFileAttributes(ptr)
		if e != nil || attrs&(0x400|0x1000) != 0 {
			return false
		}
		parent := filepath.Dir(p)
		if parent == p {
			return false
		}
		p = parent
	}
	return true
}
