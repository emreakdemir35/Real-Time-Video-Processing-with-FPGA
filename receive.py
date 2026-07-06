import socket
import numpy as np
import cv2

UDP_IP = "0.0.0.0"
UDP_PORT = 5000
CHUNK_SIZE = 640
FRAME_HEIGHT = 480

sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
sock.setsockopt(socket.SOL_SOCKET, socket.SO_RCVBUF, 1024 * 1024 * 4) 
sock.bind((UDP_IP, UDP_PORT))
sock.setblocking(False)

raw_buffer = np.zeros((FRAME_HEIGHT, CHUNK_SIZE), dtype=np.uint8)
display_buffer = np.zeros((FRAME_HEIGHT, CHUNK_SIZE), dtype=np.uint8)
RFC_SIGNATURE = b'\x00\x00\x05\x00'

last_line = -1
frame_ready = False

print("Bulletproof Auto-Aligner Başlatıldı...")

try:
    while True:
        while True:
            try:
                data, _ = sock.recvfrom(2048)
                sig_index = data.find(RFC_SIGNATURE, 8, 24)
                
                if sig_index != -1:
                    line_number = (data[sig_index + 4] << 8) | data[sig_index + 5]
                    payload_start = sig_index + 8
                    
                    if 0 <= line_number < FRAME_HEIGHT and (len(data) >= (payload_start + CHUNK_SIZE)):
                        payload = data[payload_start : payload_start + CHUNK_SIZE]
                        raw_buffer[line_number, :] = np.frombuffer(payload, dtype=np.uint8)

                        if line_number < (last_line - 100):
                            frame_ready = True

                        last_line = line_number
            except BlockingIOError:
                break 
            except Exception:
                pass 

        if frame_ready:
            np.copyto(display_buffer, raw_buffer)
            display_buffer.view(np.uint32).byteswap(inplace=True)
            cv2.imshow("FPGA Canli (Auto-Aligning)", display_buffer)
            frame_ready = False

        if cv2.waitKey(1) & 0xFF == ord('q'):
            break
except KeyboardInterrupt:
    pass
finally:
    cv2.destroyAllWindows()
    sock.close()