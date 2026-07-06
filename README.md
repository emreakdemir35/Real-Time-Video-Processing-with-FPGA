# Real-Time-Video-Processing-with-FPGA
A real-time, hardware-accelerated FPGA Video ISP over UDP/Ethernet. Features a custom VHDL AXI4-Stream pipeline for zero-latency filtering (Sobel, Gaussian) and an auto-aligning, zero-allocation Python receiver for seamless PC-FPGA video streaming.
Key Engineering Features

1. Bulletproof AXI4-Stream Pipeline & Deadlock Prevention
Handling high-speed video streams over a lossy protocol (UDP) often leads to missing tlast signals, causing Xilinx Width Converters and FIFOs to permanently deadlock (backpressure stalls). To solve this:

Hardware Watchdog Timers: The rtp_packetizer features a custom VHDL watchdog that detects pipeline stalls and triggers a FLUSH_PACKET state to discard corrupted frames.

VIO Master Reset: Integrated a Virtual Input/Output (VIO) synchronized master reset to instantly flush MAC RX FIFOs and Width Converters without needing to reprogram the FPGA.

DUMP State in Parser: The custom udp_video_parser actively discards oversized network garbage (e.g., ARP/Broadcast packets), preventing byte-misalignment in the AXI stream.

2. "Game Engine" Architecture Python Receiver
Standard Python multi-threading and queues caused severe Garbage Collection (GC) spikes, memory leaks, and "ghosting" effects. The final receiver is heavily optimized:

Zero-Allocation Double Buffering: Pre-allocated NumPy arrays (np.zeros) ensure 0 bytes of RAM are dynamically allocated during the live stream.

In-Place Byteswapping: Fixes 32-bit hardware endianness inversion entirely in C-level memory (.byteswap(inplace=True)), bypassing Python loops.

Non-Blocking Sockets: Reads directly from OS-level buffers (4MB) without threading overhead, rendering frames only when a full line sequence is verified.

3. Auto-Aligning (Self-Healing) Synchronization
Network jitters can cause byte-shifts in UDP payloads. The receiver dynamically scans for a custom RFC signature (0x00, 0x00, 0x05, 0x00) within the header rather than relying on static offsets. If the hardware shifts by a byte, the software adapts in milliseconds, guaranteeing zero screen tearing.

The Hardware ISP Core (VHDL)
The central processing unit features a hardware multiplexer controlled via Vivado VIO, allowing real-time switching between 5 custom-built image filters:

Sobel Edge Detection: 3x3 convolution matrix calculating X and Y gradients using Line Buffers (BRAM).

Gaussian Blur: Hardware-optimized noise reduction using logical bit-shifts (sll) instead of DSP multiplier blocks to save FPGA resources.

Standard Deviation (MAD): Mean Absolute Deviation approximation to highlight local texture details.

Range Amplitude: Extracts local contrast by calculating Max - Min in a sliding 3x3 window.

Digital Gain / Multiplier: Real-time brightness amplification with hardware saturation to prevent 8-bit overflow.

Tech Stack
Hardware / FPGA: VHDL, Xilinx Vivado, AXI4-Stream, IP Integrator (Block Design), VIO (Virtual I/O).

Software: Python 3, OpenCV (cv2), NumPy, Socket (UDP/IP).

Concepts: Network Packet Parsing, DSP, Convolutional Filters, Hardware Backpressure, Endianness, Memory Management.

How to Run
Synthesize Hardware: Open the project in Vivado, generate the bitstream, and program your FPGA board.

Start Receiver: Run receiver.py on the host PC to open port 5000 and avoid OS-level ICMP "Destination Unreachable" errors.

Start Transmitter: Run sender.py to capture webcam feed and stream it to the FPGA's IP address.

Control: Open Vivado Hardware Manager and use the VIO interface to switch filters (001 for Sobel, 010 for Gaussian, etc.) or trigger a system reset.

Future Roadmap (V2.0)
Transitioning from 8-bit Grayscale to 24-bit RGB processing.

Implementing a hardware RGB to YCbCr converter to apply convolutions strictly to the Luma (Y) channel, saving logic resources.

Replacing VIO controls with an AXI4-Lite interface to allow filter threshold configuration directly via a MicroBlaze/Zynq processor or Python script.

<img width="1280" height="485" alt="image" src="https://github.com/user-attachments/assets/9c1cfed6-9f40-4f13-809c-1704472da972" />
<img width="1919" height="729" alt="image" src="https://github.com/user-attachments/assets/c9bf7a67-63e3-452d-8235-c95a8f08f2b2" />
<img width="1919" height="729" alt="image" src="https://github.com/user-attachments/assets/779e1a5a-4f84-4f5a-b85d-2ca3d2556ddc" />
<img width="1919" height="722" alt="image" src="https://github.com/user-attachments/assets/ec03e002-8809-48c2-a6df-00a3c128d65b" />
<img width="1919" height="748" alt="image" src="https://github.com/user-attachments/assets/b60b0779-1d14-429f-9bc9-4ace996170e4" />



