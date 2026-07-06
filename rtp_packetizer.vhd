-- STREAMING_CHUNK: Kütüphaneler ve Entity Tan?m?
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity rtp_packetizer is
Generic (
G_WATCHDOG_LIMIT : integer := 625000
);
Port (
clk                 : in STD_LOGIC;
rst_n               : in STD_LOGIC;

    s_axis_tdata        : in std_logic_vector(31 downto 0);
    s_axis_tvalid       : in std_logic;
    s_axis_tready       : out std_logic;
    s_axis_tuser        : in std_logic;
    s_axis_tlast        : in std_logic;

    i_height            : in unsigned(15 downto 0);
    i_packets_per_line  : in unsigned(7 downto 0);
    i_timestamp_inc     : in unsigned(31 downto 0);

    ethernet_tdata      : out STD_LOGIC_vector(7 downto 0);
    ethernet_tvalid     : out STD_LOGIC;
    ethernet_tlast      : out STD_LOGIC;
    ethernet_tuser      : out STD_LOGIC;
    ethernet_tready     : in STD_LOGIC;

    dbg_state          : out STD_LOGIC_VECTOR(2 downto 0);
    dbg_watchdog_trips : out STD_LOGIC_VECTOR(7 downto 0);
    dbg_watchdog_pulse : out STD_LOGIC
);


end rtp_packetizer;

-- STREAMING_CHUNK: Mimari ve Durum Makinesi
architecture Behavioral of rtp_packetizer is

type header_array_type is array (0 to 41) of std_logic_vector(7 downto 0);
type state_type is (IDLE, WAIT_PACKET, SEND_IP_HDR, SEND_RTP_HDR, SEND_RFC_HDR, SEND_PAYLOAD, FLUSH_PACKET);
signal current_state : state_type := IDLE;

signal seq_num          : unsigned(15 downto 0) := (others => '0');
signal pixel_counter    : integer range 0 to 500 := 0;
signal byte_counter     : integer range 0 to 63 := 0;

signal ext_frame_id     : unsigned(15 downto 0) := (others => '0');
signal ext_line_number  : unsigned(15 downto 0) := (others => '0');

signal watchdog_cnt     : unsigned(31 downto 0) := (others => '0');
signal watchdog_trips   : unsigned(7 downto 0)  := (others => '0');
signal watchdog_trip    : std_logic;
signal watchdog_pulse   : std_logic := '0';

signal header_buffer : header_array_type := (
    x"04", x"7C", x"16", x"A8", x"7E", x"23", x"00", x"0A", x"35", x"01", x"02", x"03", x"08", x"00",
    x"45", x"00", x"02", x"B0", x"00", x"00", x"40", x"00", x"40", x"11", x"B4", x"D7",
    x"C0", x"A8", x"01", x"0A", x"C0", x"A8", x"01", x"0B",
    x"13", x"88", x"13", x"88", x"02", x"9C", x"00", x"00"
);


begin
ethernet_tuser <= '0';

-- STREAMING_CHUNK: Tready Sinyali ve Watchdog Mant???
s_axis_tready <= '1' when (current_state = WAIT_PACKET and ethernet_tready = '1') else
                 '1' when (current_state = SEND_PAYLOAD and byte_counter = 3 and ethernet_tready = '1') else
                 '1' when (current_state = FLUSH_PACKET) else
                 '0';

-- Watchdog art?k FLUSH_PACKET durumunda da bizi koruyor!
watchdog_trip <= '1' when (current_state /= WAIT_PACKET
                            and watchdog_cnt >= to_unsigned(G_WATCHDOG_LIMIT, 32))
                      else '0';

dbg_watchdog_trips <= std_logic_vector(watchdog_trips);
dbg_watchdog_pulse <= watchdog_pulse;
with current_state select dbg_state <=
    "000" when IDLE, "001" when WAIT_PACKET, "010" when SEND_IP_HDR,
    "011" when SEND_RTP_HDR, "100" when SEND_RFC_HDR, "101" when SEND_PAYLOAD,
    "110" when FLUSH_PACKET, "111" when others;

process(current_state, byte_counter, s_axis_tdata, s_axis_tvalid, s_axis_tlast, seq_num, ext_frame_id, ext_line_number, pixel_counter, i_height)
begin
    ethernet_tvalid <= '0';
    ethernet_tlast  <= '0';
    ethernet_tdata  <= x"00";

    case current_state is
        when IDLE | WAIT_PACKET | FLUSH_PACKET => null;

        when SEND_IP_HDR =>
            ethernet_tvalid <= '1';
            ethernet_tdata  <= header_buffer(byte_counter);

        when SEND_RTP_HDR =>
            ethernet_tvalid <= '1';
            case byte_counter is
                when 0 => ethernet_tdata <= x"80";
                when 1 =>
                    if (ext_line_number = (i_height - 1)) then ethernet_tdata <= x"E0";
                    else ethernet_tdata <= x"60"; end if;
                when 2 => ethernet_tdata <= std_logic_vector(seq_num(15 downto 8));
                when 3 => ethernet_tdata <= std_logic_vector(seq_num(7 downto 0));
                when 4 => ethernet_tdata <= x"00";
                when 5 => ethernet_tdata <= x"00";
                when 6 => ethernet_tdata <= std_logic_vector(ext_frame_id(15 downto 8));
                when 7 => ethernet_tdata <= std_logic_vector(ext_frame_id(7 downto 0));
                when 8 => ethernet_tdata <= X"1A"; when 9 => ethernet_tdata <= X"2B";
                when 10 => ethernet_tdata <= X"3C"; when 11 => ethernet_tdata <= X"4D";
                when others => ethernet_tdata <= x"00";
            end case;

        when SEND_RFC_HDR =>
            ethernet_tvalid <= '1';
            case byte_counter is
                when 0 | 1 => ethernet_tdata <= x"00";
                when 2 => ethernet_tdata <= x"05";
                when 3 => ethernet_tdata <= x"00";
                when 4 => ethernet_tdata <= '0' & std_logic_vector(ext_line_number(14 downto 8));
                when 5 => ethernet_tdata <= std_logic_vector(ext_line_number(7 downto 0));
                when 6 | 7 => ethernet_tdata <= x"00";
                when others => ethernet_tdata <= x"00";
            end case;

        when SEND_PAYLOAD =>
            ethernet_tvalid <= s_axis_tvalid;
            case byte_counter is
                when 0 => ethernet_tdata <= s_axis_tdata(31 downto 24);
                when 1 => ethernet_tdata <= s_axis_tdata(23 downto 16);
                when 2 => ethernet_tdata <= s_axis_tdata(15 downto 8);
                when 3 => ethernet_tdata <= s_axis_tdata(7 downto 0);
                when others => ethernet_tdata <= x"00";
            end case;

            if (pixel_counter = 159 or s_axis_tlast = '1') and byte_counter = 3 then
                ethernet_tlast <= '1';
            end if;
    end case;
end process;

-- STREAMING_CHUNK: Ana Proses (Watchdog Kurtarma Modu)
process(clk)
begin
    if rising_edge(clk) then
        if rst_n = '0' then
            current_state   <= IDLE;
            byte_counter    <= 0;
            pixel_counter   <= 0;
            seq_num         <= (others => '0');
            ext_frame_id    <= (others => '0');
            ext_line_number <= (others => '0');
            watchdog_cnt    <= (others => '0');
            watchdog_trips  <= (others => '0');
            watchdog_pulse  <= '0';

        elsif watchdog_trip = '1' then
            -- KR?T?K DE????KL?K: Çift kademeli kurtarma!
            -- E?er FLUSH yaparken bile kilitli kald?ysak ana menüye dön.
            if current_state = FLUSH_PACKET then
                current_state <= WAIT_PACKET;
            else
                current_state <= FLUSH_PACKET;
            end if;
            
            byte_counter   <= 0;
            pixel_counter  <= 0;
            watchdog_cnt   <= (others => '0');
            watchdog_trips <= watchdog_trips + 1;
            watchdog_pulse <= '1';

        else
            watchdog_pulse <= '0';

            -- Watchdog Sayaç Yönetimi
            if current_state = WAIT_PACKET then
                watchdog_cnt <= (others => '0');
            elsif current_state = FLUSH_PACKET then
                if s_axis_tvalid = '1' then
                    watchdog_cnt <= (others => '0');
                else
                    watchdog_cnt <= watchdog_cnt + 1;
                end if;
            elsif current_state = SEND_PAYLOAD then
                if ethernet_tready = '1' and s_axis_tvalid = '1' then
                    watchdog_cnt <= (others => '0');
                else
                    watchdog_cnt <= watchdog_cnt + 1;
                end if;
            else
                if ethernet_tready = '1' then
                    watchdog_cnt <= (others => '0');
                else
                    watchdog_cnt <= watchdog_cnt + 1;
                end if;
            end if;

            case current_state is
                when IDLE =>
                    current_state <= WAIT_PACKET;

                when WAIT_PACKET =>
                    if s_axis_tvalid = '1' and ethernet_tready = '1' then
                        if s_axis_tlast = '1' then
                            current_state <= WAIT_PACKET;
                        else
                            ext_frame_id    <= unsigned(s_axis_tdata(7 downto 0)) & unsigned(s_axis_tdata(15 downto 8));
                            ext_line_number <= unsigned(s_axis_tdata(23 downto 16)) & unsigned(s_axis_tdata(31 downto 24));
                            byte_counter  <= 0;
                            pixel_counter <= 0;
                            current_state <= SEND_IP_HDR;
                        end if;
                    end if;

                when SEND_IP_HDR =>
                    if ethernet_tready = '1' then
                        if byte_counter = 41 then byte_counter <= 0; current_state <= SEND_RTP_HDR;
                        else byte_counter <= byte_counter + 1; end if;
                    end if;

                when SEND_RTP_HDR =>
                    if ethernet_tready = '1' then
                        if byte_counter = 11 then byte_counter <= 0; current_state <= SEND_RFC_HDR;
                        else byte_counter <= byte_counter + 1; end if;
                    end if;

                when SEND_RFC_HDR =>
                    if ethernet_tready = '1' then
                        if byte_counter = 7 then byte_counter <= 0; current_state <= SEND_PAYLOAD;
                        else byte_counter <= byte_counter + 1; end if;
                    end if;

                when SEND_PAYLOAD =>
                    if ethernet_tready = '1' and s_axis_tvalid = '1' then
                        if byte_counter = 3 then
                            byte_counter <= 0;
                            if pixel_counter = 159 or s_axis_tlast = '1' then
                                pixel_counter <= 0;
                                seq_num       <= seq_num + 1;
                                current_state <= WAIT_PACKET;
                            else
                                pixel_counter <= pixel_counter + 1;
                            end if;
                        else
                            byte_counter <= byte_counter + 1;
                        end if;
                    end if;
                    
                when FLUSH_PACKET =>
                    if s_axis_tvalid = '1' and s_axis_tlast = '1' then
                        current_state <= WAIT_PACKET;
                    end if;
            end case;
        end if;
    end if;
end process;


end Behavioral;