import subprocess, sys

def test_python_version():
    assert sys.version_info >= (3, 11)

def test_tools_on_path():
    for tool in ("verible-verilog-syntax", "verilator"):
        assert subprocess.run(["which", tool], capture_output=True).returncode == 0, tool
