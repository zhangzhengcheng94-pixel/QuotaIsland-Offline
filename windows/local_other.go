//go:build !windows

package main

import (
	"os"
	"path/filepath"
)

func localPath(p string) bool {
	for {
		f, e := os.Lstat(p)
		if e != nil || f.Mode()&os.ModeSymlink != 0 {
			return false
		}
		if p == filepath.Dir(p) {
			return true
		}
		p = filepath.Dir(p)
	}
}
