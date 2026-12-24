package main

import (
	"bytes"
	"testing"
)

func TestMachineHelp(t *testing.T) {
	root := newRootCmd()
	var buf bytes.Buffer
	root.SetOut(&buf)
	root.SetErr(&buf)
	root.SetArgs([]string{"--help"})

	if err := root.Execute(); err != nil {
		t.Fatalf("--help failed: %v", err)
	}

	out := buf.String()
	if !bytes.Contains(buf.Bytes(), []byte("install")) || !bytes.Contains(buf.Bytes(), []byte("decrypt")) {
		t.Errorf("expected the help to mention install and decrypt, got: %s", out)
	}
}

func TestInstallHelp(t *testing.T) {
	root := newRootCmd()
	var buf bytes.Buffer
	root.SetOut(&buf)
	root.SetErr(&buf)
	root.SetArgs([]string{"install", "--help"})

	if err := root.Execute(); err != nil {
		t.Fatalf("install --help failed: %v", err)
	}

	out := buf.String()
	expectedFlags := []string{
		"--flake",
		"--extra-files",
		"--ssh-port",
		"--identity-file",
		"--copy-host-keys",
		"--print-build-logs",
		"--debug",
		"--vm-test",
		"--build-on-remote",
		"--no-substitute-on-destination",
		"--kexec",
		"--key",
		"--temp-folder",
	}

	for _, flag := range expectedFlags {
		if !bytes.Contains(buf.Bytes(), []byte(flag)) {
			t.Errorf("expected install help to contain flag %q, got: %s", flag, out)
		}
	}
}

func TestDecryptHelp(t *testing.T) {
	root := newRootCmd()
	var buf bytes.Buffer
	root.SetOut(&buf)
	root.SetErr(&buf)
	root.SetArgs([]string{"decrypt", "--help"})

	if err := root.Execute(); err != nil {
		t.Fatalf("decrypt --help failed: %v", err)
	}

	out := buf.String()
	expectedFlags := []string{
		"--key",
		"--temp-folder",
	}

	for _, flag := range expectedFlags {
		if !bytes.Contains(buf.Bytes(), []byte(flag)) {
			t.Errorf("expected decrypt help to contain flag %q, got: %s", flag, out)
		}
	}
}
