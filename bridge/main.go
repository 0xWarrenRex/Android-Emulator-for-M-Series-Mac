package main

import (
	"bufio"
	"context"
	"fmt"
	"google.golang.org/grpc"
	"google.golang.org/grpc/credentials/insecure"
	"google.golang.org/grpc/metadata"
	"io"
	"log"
	pb "orbit.local/bridge/wire"
	"os"
	"path/filepath"
	"strings"
	"time"
	"unicode/utf8"
)

const service = "/android.emulation.control.EmulatorController/"

func credential() string {
	home, _ := os.UserHomeDir()
	files, _ := filepath.Glob(filepath.Join(home, "Library/Caches/TemporaryItems/avd/running/pid_*.ini"))
	for _, file := range files {
		data, _ := os.ReadFile(file)
		d := map[string]string{}
		for _, line := range strings.Split(string(data), "\n") {
			k, v, _ := strings.Cut(line, "=")
			d[k] = strings.TrimSpace(v)
		}
		if d["avd.id"] == "OrbitPlay" && d["grpc.port"] == "8582" && d["port.serial"] == "5582" {
			return d["grpc.token"]
		}
	}
	return ""
}
func main() {
	if len(os.Args) != 2 {
		return
	}
	token := credential()
	if token == "" {
		log.Fatal("OrbitPlay not ready")
	}
	conn, err := grpc.NewClient("passthrough:///127.0.0.1:8582", grpc.WithTransportCredentials(insecure.NewCredentials()))
	if err != nil {
		log.Fatal(err)
	}
	defer conn.Close()
	ctx := metadata.AppendToOutgoingContext(context.Background(), "authorization", "Bearer "+token)
	if os.Args[1] == "--clipboard" {
		const limit = 256 * 1024
		data, err := io.ReadAll(io.LimitReader(os.Stdin, limit+1))
		if err != nil || len(data) == 0 || len(data) > limit || !utf8.Valid(data) {
			os.Exit(2)
		}
		c, cancel := context.WithTimeout(ctx, 2*time.Second)
		defer cancel()
		clip := &pb.ClipData{Text: string(data)}
		if conn.Invoke(c, service+"setClipboard", clip, &pb.Empty{}) != nil {
			os.Exit(3)
		}
		for i := 0; i < 20; i++ {
			time.Sleep(25 * time.Millisecond)
			var echo pb.ClipData
			if conn.Invoke(c, service+"getClipboard", &pb.Empty{}, &echo) != nil {
				os.Exit(4)
			}
			if echo.Text == clip.Text {
				time.Sleep(100 * time.Millisecond)
				return
			}
		}
		os.Exit(5)
	}
	go func() {
		input := bufio.NewScanner(os.Stdin)
		for input.Scan() {
			s := input.Text()
			var id, x, y, p int32
			var req any
			method := "sendTouch"
			if _, err := fmt.Sscanf(s, "T %d %d %d %d", &id, &x, &y, &p); err == nil {
				req = &pb.Touch{Touches: []*pb.Contact{{Identifier: id, X: x, Y: y, Pressure: p, TouchMajor: 7, TouchMinor: 7}}}
			} else if _, err := fmt.Sscanf(s, "K %d %d", &id, &p); err == nil {
				method = "sendKey"
				req = &pb.Key{CodeType: 4, KeyCode: id, EventType: p}
			} else {
				continue
			}
			c, cancel := context.WithTimeout(ctx, time.Second)
			err := conn.Invoke(c, service+method, req, &pb.Empty{})
			cancel()
			if err != nil {
				log.Print(err)
			}
		}
		os.Exit(0)
	}()
	stream, err := conn.NewStream(ctx, &grpc.StreamDesc{ServerStreams: true}, service+"streamScreenshot")
	if err != nil {
		log.Fatal(err)
	}
	if err = stream.SendMsg(&pb.Format{Format: 1, Transport: &pb.Transport{Channel: 1, Handle: os.Args[1]}}); err != nil {
		log.Fatal(err)
	}
	stream.CloseSend()
	for {
		var f pb.Frame
		if err = stream.RecvMsg(&f); err != nil {
			log.Fatal(err)
		}
		if f.Format.GetWidth() > 0 {
			fmt.Println(f.Format.Width, f.Format.Height, f.Format.GetRotation().GetRotation(), f.Seq)
		}
	}
}
