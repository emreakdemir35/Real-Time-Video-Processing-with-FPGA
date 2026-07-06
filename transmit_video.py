import cv2
import socket
import struct
import time

# --- AĞ AYARLARI ---
FPGA_IP = "192.168.1.10" 
UDP_PORT = 8080
CHUNK_SIZE = 640
FRAME_WIDTH = 640
FRAME_HEIGHT = 480

sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)

# 80 Mbps gibi yüksek hızlarda Windows soket tamponu anında dolabilir.
# OS'e "Bana devasa bir gönderme tamponu (4MB) ayır" diyoruz.
sock.setsockopt(socket.SOL_SOCKET, socket.SO_SNDBUF, 1024 * 1024 * 4)

cap = cv2.VideoCapture(0)
cap.set(cv2.CAP_PROP_FRAME_WIDTH, FRAME_WIDTH)
cap.set(cv2.CAP_PROP_FRAME_HEIGHT, FRAME_HEIGHT)

# Kameranın FPS'ini zorla (Eğer destekliyorsa)
cap.set(cv2.CAP_PROP_FPS, 30)

frame_id = 0
packet_counter = 0

print(f"[{FPGA_IP}:{UDP_PORT}] Yüksek Hız (80Mbps) Modunda Gönderim Başladı...")
print("DURDURMAK ICIN EKRANA TIKLAYIP 'q' TUSUNA BASIN.")

try:
    while True:
        ret, frame = cap.read()
        if not ret: 
            break
        
        # Siyah beyaz yap (1 Byte = 1 Piksel)
        gray_frame = cv2.cvtColor(frame, cv2.COLOR_BGR2GRAY)
        data = gray_frame.tobytes()
        
        # 480 satırın tamamını hızlıca gönder
        for i in range(FRAME_HEIGHT):
            start_idx = i * CHUNK_SIZE
            chunk_data = data[start_idx : start_idx + CHUNK_SIZE]
            
            # Başlık: FrameID (2 Byte) + Satır Numarası (2 Byte)
            header = struct.pack("!HH", frame_id % 65536, i)
            
            try:
                # Paketi gönder
                sock.sendto(header + chunk_data, (FPGA_IP, UDP_PORT))
                packet_counter += 1
            except BlockingIOError:
                # Eger OS tamponu dolduysa kodu çökertme, cok kisa bir sure bekle
                time.sleep(0.001) 
                sock.sendto(header + chunk_data, (FPGA_IP, UDP_PORT))
                packet_counter += 1

        if frame_id % 30 == 0:
            print(f"Kare ID: {frame_id} | Giden Toplam Paket: {packet_counter}")

        frame_id += 1
        
        cv2.imshow('PC Kamera (Verici)', gray_frame)
        
        # 1ms bekleme, hem GUI'yi canlı tutar hem de saniyede 30-40 kareyi geçmemesini (hız sınırı) sağlar
        if cv2.waitKey(1) & 0xFF == ord('q'): 
            break

except KeyboardInterrupt:
    print("\nAktarım kullanıcı tarafından durduruldu.")
finally:
    cap.release()
    cv2.destroyAllWindows()
    sock.close()