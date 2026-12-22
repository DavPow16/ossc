Unofficial OSSC firmware: upstream [marqs85/ossc](https://github.com/marqs85/ossc) plus a selectable audio source for AV1 (*Audio options > AV1 audio source*: SCART, AV2 jack or AV3 jack).

- For the original OSSC (not OSSC Pro), board rev 1.6 or newer. Tested on rev 1.8 only.
- The FPGA bitstream is the one from the matching upstream release; only the software differs.
- **If the firmware fails to boot, recovery needs a USB Blaster JTAG programmer.** Flash at your own risk.

**Installing from firmware 1.20 or newer:** copy the `.bin` to the `fw` folder of a FAT32/exFAT SD card, then use *Fw. update*.

**Installing from older firmware:** the `.bin` must be written raw to the card device (e.g. with `dd`), which erases the card.
