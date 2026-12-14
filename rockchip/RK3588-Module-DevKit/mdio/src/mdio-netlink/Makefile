# mdio-netlink 内核模块 ko(与内核 vermagic 绑定):
#   make                         # 板上,前置 /lib/modules/$(uname -r)/build 存在
#   make KDIR=<内核树> ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu-   # 交叉
#   make clean
# 实际构建在 src/(kbuild Makefile 为上游原样,-I$(src)/../include 指向本组件 include/)
.PHONY: all clean

all:
	$(MAKE) -C src

clean:
	$(MAKE) -C src clean
