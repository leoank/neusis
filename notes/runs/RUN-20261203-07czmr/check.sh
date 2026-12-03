#!/usr/bin/env bash
# what the test jobs run inside the dev shell: the node's name, then numpy
echo "node $(hostname -s)"
python -c 'import numpy; print("numpy", numpy.__version__)'
