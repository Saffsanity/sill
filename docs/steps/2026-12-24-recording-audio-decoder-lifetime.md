**Recording releases the previous audio decoder when its source changes (2026-12-24, branch `recording-audio-decoder-lifetime` from main at 0c776bc5).**

The recorder kept an AudioToolbox converter and two PCM buffers for every audio epoch until Stop (#643). The host sends a new format before the first packet of the epoch. The recorder receives both in order on its serial queue. It now keeps only the decoder for the latest format it successfully opens and skips packets for older epochs.

A local macOS probe sent the production recorder 256 AAC-ELD formats through its audio tap. At the end of the queue, the original recorder held 256 decoders and the patched recorder held one, for epoch 256. Memory use on an iPhone or iPad has yet to be measured.
