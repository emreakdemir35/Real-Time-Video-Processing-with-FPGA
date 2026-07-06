

-- STREAMING_CHUNK: Kütüphaneler ve Entity Tan?m?
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity udp_video_parser is
Generic (
G_WIDTH           : integer := 640;
G_HEIGHT          : integer := 480;
G_TARGET_UDP_PORT : std_logic_vector(15 downto 0) := x"1F90"
);
Port (
clk             : in STD_LOGIC;
reset           : in STD_LOGIC;

    -- RX FIFO'dan (MAC'ten) Gelen AXI-Stream
    s_axis_tdata    : in  STD_LOGIC_VECTOR(7 downto 0);
    s_axis_tvalid   : in  STD_LOGIC;
    s_axis_tlast    : in  STD_LOGIC;
    s_axis_tready   : out STD_LOGIC;

    -- Width Converter'a Giden AXI-Stream
    m_axis_vid_tdata  : out STD_LOGIC_VECTOR(7 downto 0);
    m_axis_vid_tvalid : out STD_LOGIC;
    m_axis_vid_tlast  : out STD_LOGIC;
    m_axis_vid_tuser  : out STD_LOGIC;
    m_axis_vid_tready : in  STD_LOGIC;

    -- Debug Portlar? (Watchdog iptal edildi?i için kullan?lm?yor ama pinler kals?n)
    dbg_state           : out STD_LOGIC_VECTOR(2 downto 0);
    dbg_watchdog_trips  : out STD_LOGIC_VECTOR(7 downto 0);
    dbg_watchdog_pulse  : out STD_LOGIC
);


end udp_video_parser;

-- STREAMING_CHUNK: Mimari ve Durum Makinesi
architecture Behavioral of udp_video_parser is

type t_state is (IDLE, SKIP_HDR, STREAM_ALL, DUMP_PACKET);
signal state : t_state := IDLE;

signal byte_counter    : unsigned(15 downto 0) := (others => '0');
signal is_valid_packet : std_logic := '1';


begin
-- =========================================================================
-- KOMB?NASYONEL ÇIKI? (Firewall)
-- =========================================================================
m_axis_vid_tdata  <= s_axis_tdata;
m_axis_vid_tvalid <= s_axis_tvalid when state = STREAM_ALL and byte_counter < 644 else '0';
s_axis_tready     <= m_axis_vid_tready when state = STREAM_ALL and byte_counter < 644 else '1';
m_axis_vid_tlast  <= '1' when state = STREAM_ALL and (byte_counter = 643 or s_axis_tlast = '1') else '0';
m_axis_vid_tuser  <= '0';

-- Debug ciktilari
dbg_watchdog_trips <= x"00";
dbg_watchdog_pulse <= '0';
with state select dbg_state <=
    "000" when IDLE,
    "001" when SKIP_HDR,
    "010" when STREAM_ALL,
    "011" when DUMP_PACKET,
    "111" when others;

-- STREAMING_CHUNK: AXI-Stream Yönetimi (Bölünemez Paket Mimarisi)
-- =========================================================================
-- SENKRON DURUM MAK?NES? (Watchdog tehlikesi tamamen kald?r?ld?)
-- =========================================================================
process(clk)
begin
    if rising_edge(clk) then
        if reset = '0' then
            state           <= IDLE;
            byte_counter    <= (others => '0');
            is_valid_packet <= '1';
        else
            case state is
                when IDLE =>
                    byte_counter    <= (others => '0');
                    is_valid_packet <= '1';
                    if s_axis_tvalid = '1' then
                        state        <= SKIP_HDR;
                        byte_counter <= to_unsigned(1, 16);
                    end if;

                when SKIP_HDR =>
                    if s_axis_tvalid = '1' then
                        if byte_counter = 12 and s_axis_tdata /= x"08" then is_valid_packet <= '0'; end if;
                        if byte_counter = 13 and s_axis_tdata /= x"00" then is_valid_packet <= '0'; end if;
                        if byte_counter = 23 and s_axis_tdata /= x"11" then is_valid_packet <= '0'; end if;
                        if byte_counter = 36 and s_axis_tdata /= G_TARGET_UDP_PORT(15 downto 8) then is_valid_packet <= '0'; end if;
                        if byte_counter = 37 and s_axis_tdata /= G_TARGET_UDP_PORT(7 downto 0) then is_valid_packet <= '0'; end if;

                        if s_axis_tlast = '1' then
                            state        <= IDLE;
                            byte_counter <= (others => '0');
                        else
                            if byte_counter = 41 then
                                if is_valid_packet = '1' then
                                    state <= STREAM_ALL;
                                else
                                    state <= DUMP_PACKET;
                                end if;
                                byte_counter <= (others => '0');
                            else
                                byte_counter <= byte_counter + 1;
                            end if;
                        end if;
                    end if;

                when DUMP_PACKET =>
                    if s_axis_tvalid = '1' and s_axis_tlast = '1' then
                    state        <= IDLE;
                    byte_counter <= (others => '0');
                end if;

           when STREAM_ALL =>
                if s_axis_tvalid = '1' then
                    if m_axis_vid_tready = '1' then
                        if s_axis_tlast = '1' then
                            -- Paket tam zamaninda veya erken bittiyse basa don
                            state <= IDLE;
                            byte_counter <= (others => '0');
                        elsif byte_counter = 643 then
                            -- HAYAT? DÜZELTME: 644 bayta ulastik ama paket hala bitmedi!
                            -- IDLE'a degil, paketin geri kalanini cöpe atmak icin DUMP'a geciyoruz.
                            state <= DUMP_PACKET; 
                            byte_counter <= (others => '0');
                        else
                            byte_counter <= byte_counter + 1;
                        end if;
                    end if;
                end if;
        end case;
    end if;
end if;


end process;

end Behavioral;
