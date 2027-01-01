# SPDX-License-Identifier: GPL-2.0-only
# External-module makefile for OnePlusOSS ace_6 panel_event_notifier.c
obj-m += panel_event_notifier.o
ccflags-y += -I$(src)/include
