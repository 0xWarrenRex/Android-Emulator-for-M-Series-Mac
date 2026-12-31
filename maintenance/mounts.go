// On the disposable maintenance guest, keep read-only APEX loops alive
// on identical RAM copies so /data can be cleanly unmounted. The guest
// exits before the next Play boot. Never detach a live system mount.
package main

import (
	"bytes"
	"crypto/sha256"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"strings"
	"syscall"
)

func ok(err error) {
	if err != nil {
		panic(err)
	}
}
func value(f string) string { v, e := os.ReadFile(f); ok(e); return strings.TrimSpace(string(v)) }
func main() {
	if os.Getuid() != 0 {
		panic("maintenance guest required")
	}
	dir, err := os.MkdirTemp("/mnt", "orbit-maint-")
	ok(err)
	paths, err := filepath.Glob("/sys/block/loop*/loop/backing_file")
	ok(err)
	count := 0
	for _, p := range paths {
		source := value(p)
		if !strings.HasPrefix(source, "/data/apex/decompressed/") || !strings.HasSuffix(source, ".decompressed.apex") {
			continue
		}
		block := filepath.Dir(filepath.Dir(p))
		name := filepath.Base(block)
		if value(block+"/ro") != "1" {
			panic("expected readonly APEX")
		}
		file, err := os.Open(source)
		ok(err)
		dst := dir + "/" + name
		out, err := os.OpenFile(dst, os.O_CREATE|os.O_EXCL|os.O_WRONLY, 0400)
		ok(err)
		h := sha256.New()
		n, err := io.Copy(io.MultiWriter(out, h), file)
		ok(err)
		ok(out.Close())
		ok(file.Close())
		tmp, err := os.Open(dst)
		ok(err)
		digest := sha256.New()
		m, err := io.Copy(digest, tmp)
		ok(err)
		if n != m || !bytes.Equal(h.Sum(nil), digest.Sum(nil)) {
			panic("mismatch")
		}
		_, err = tmp.Seek(0, 0)
		ok(err)
		dev, err := os.Open("/dev/block/" + name)
		ok(err)
		const LOOP_CHANGE_FD = 0x4c06
		_, _, errno := syscall.Syscall(syscall.SYS_IOCTL, dev.Fd(), LOOP_CHANGE_FD, tmp.Fd())
		if errno != 0 {
			panic(errno)
		}
		ok(dev.Close())
		ok(tmp.Close())
		if value(p) != dst || value(block+"/ro") != "1" {
			panic("verification failed")
		}
		count++
	}
	fmt.Println("verified read-only temporary mounts:", count)
}
