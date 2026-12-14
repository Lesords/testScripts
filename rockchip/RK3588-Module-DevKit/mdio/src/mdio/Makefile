# mdio CLI(不挑内核,板上 gcc 直接编):
#   make          -> build/mdio(链接 src/libmnl 静态库,零外部依赖)
#   make clean
CC      ?= gcc
CFLAGS  ?= -O2 -Wall -Iinclude

CLI_SRCS    := $(wildcard src/*.c)
LIBMNL_SRCS := $(wildcard src/libmnl/*.c)
CLI_OBJS    := $(CLI_SRCS:src/%.c=build/%.o)
LIBMNL_OBJS := $(LIBMNL_SRCS:src/libmnl/%.c=build/libmnl/%.o)

.PHONY: all clean

all: build/mdio

build/libmnl/%.o: src/libmnl/%.c
	@mkdir -p $(dir $@)
	$(CC) $(CFLAGS) -Isrc/libmnl -c $< -o $@

build/%.o: src/%.c
	@mkdir -p $(dir $@)
	$(CC) $(CFLAGS) -c $< -o $@

build/libmnl.a: $(LIBMNL_OBJS)
	$(AR) rcs $@ $^

build/mdio: $(CLI_OBJS) build/libmnl.a
	$(CC) $(CFLAGS) -T src/cmds.ld -o $@ $(CLI_OBJS) build/libmnl.a

clean:
	rm -rf build
