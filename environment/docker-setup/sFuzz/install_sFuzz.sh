#!/bin/bash

set -e

cd /home/test/tools/sFuzz

# Download and patch sFuzz
git clone --recursive https://github.com/duytai/sFuzz
cd /home/test/tools/sFuzz/sFuzz
git checkout eb690d4287af4c7dc0ecfce7447e4b4462775d55
patch -p1 < ../sFuzz.patch

# Claude fixes start
cat >> cmake/Hunter/config.cmake << 'EOF'

hunter_config(Boost Version 1.65.1 URL "https://master.dl.sourceforge.net/project/boost/boost/1.65.1/boost_1_65_1.tar.bz2" SHA1 4a5b0c3c1b1b9a4d6cb6a6cc395e903e76f76720)
# Claude fixes end

# Install dependencies
#sudo ./scripts/install_cmake.sh --prefix /usr/local
cd /home/test/tools/sFuzz/
wget https://github.com/Kitware/CMake/releases/download/v3.28.4/cmake-3.28.4.tar.gz
tar -xvzf cmake-3.28.4.tar.gz
cd /home/test/tools/sFuzz/cmake-3.28.4/
./bootstrap
make
sudo make install

cd /home/test/tools/sFuzz/sFuzz/
sudo ./scripts/install_deps.sh

# Build sFuzz
mkdir build
cd /home/test/tools/sFuzz/sFuzz/build
cmake ..
cd /home/test/tools/sFuzz/sFuzz/build/fuzzer
make

# Add environments
cp /home/test/tools/sFuzz/sFuzz/build/fuzzer/fuzzer /home/test/tools/sFuzz/fuzzer
