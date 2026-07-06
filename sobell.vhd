library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity sobel_filter is
Generic (
G_WIDTH     : integer := 640;
G_THRESHOLD : integer := 100
);
Port (
clk             : in STD_LOGIC;
reset           : in STD_LOGIC;

    -- Giris (FIFO'dan gelen)
    s_axis_tdata    : in  STD_LOGIC_VECTOR(7 downto 0);
    s_axis_tvalid   : in  STD_LOGIC;
    s_axis_tlast    : in  STD_LOGIC;
    s_axis_tuser    : in  STD_LOGIC;
    s_axis_tready   : out STD_LOGIC;
    
    -- Cikis (Width Converter'a giden)
    m_axis_tdata    : out STD_LOGIC_VECTOR(7 downto 0);
    m_axis_tvalid   : out STD_LOGIC;
    m_axis_tlast    : out STD_LOGIC;
    m_axis_tuser    : out STD_LOGIC;
    m_axis_tready   : in  STD_LOGIC
);


end sobel_filter;

architecture Behavioral of sobel_filter is

-- BRAM Line Buffers
type line_buffer_type is array (0 to G_WIDTH-1) of std_logic_vector(7 downto 0);
signal line_buf_1 : line_buffer_type := (others => (others => '0'));
signal line_buf_2 : line_buffer_type := (others => (others => '0'));

signal wr_ptr   : integer range 0 to G_WIDTH-1 := 0;
signal byte_cnt : unsigned(15 downto 0) := (others => '0');

-- Sobel Pikselleri
signal p11, p12, p13 : unsigned(7 downto 0) := (others => '0');
signal p21, p22, p23 : unsigned(7 downto 0) := (others => '0');
signal p31, p32, p33 : unsigned(7 downto 0) := (others => '0');

-- Pipeline Kaydedicileri (Sadece 4 stage yeterli)
signal valid_pipe  : std_logic_vector(3 downto 0) := (others => '0');
signal last_pipe   : std_logic_vector(3 downto 0) := (others => '0');
signal user_pipe   : std_logic_vector(3 downto 0) := (others => '0');
signal bypass_pipe : std_logic_vector(3 downto 0) := (others => '0');

-- Orijinal Python Header verisi icin gecikme hatti
type delay_pipe_t is array (0 to 3) of std_logic_vector(7 downto 0);
signal raw_data_pipe : delay_pipe_t := (others => (others => '0'));

-- Matematik
signal gx_p, gx_n, gy_p, gy_n : unsigned(10 downto 0) := (others => '0');
signal gx_abs, gy_abs         : unsigned(10 downto 0) := (others => '0');
signal g_sum                  : unsigned(11 downto 0) := (others => '0');


begin

-- Filtre daima karsi taraf (downstream) hazirsa hazirdir.
s_axis_tready <= m_axis_tready;

process(clk)
begin
    if rising_edge(clk) then
        if reset = '0' then
            wr_ptr <= 0;
            byte_cnt <= (others => '0');
            valid_pipe <= (others => '0');
            
        -- ??TE HAYAT KURTARAN ?ART:
        -- m_axis_tready = '0' ise (RTP Packetizer ba?l?k basarken durdurduysa), 
        -- bu blo?a H?Ç G?RME! Pipeline'daki tüm veriler milim k?p?rdamadan donup beklesin.
        elsif m_axis_tready = '1' then
            
            -- ==========================================
            -- STAGE 1: Giri? ve Bellek Güncelleme
            -- ==========================================
            valid_pipe(0)    <= s_axis_tvalid;
            last_pipe(0)     <= s_axis_tlast;
            user_pipe(0)     <= s_axis_tuser;
            raw_data_pipe(0) <= s_axis_tdata;
            
            -- Sadece gecerli veri akarken islem yap (BOSLUK YAKALAMA)
            if s_axis_tvalid = '1' then
                if byte_cnt < 4 then
                    bypass_pipe(0) <= '1';
                else
                    bypass_pipe(0) <= '0';
                    
                    -- Pikselleri kaydir
                    p11 <= p12; p12 <= p13;
                    p21 <= p22; p22 <= p23;
                    p31 <= p32; p32 <= p33;
                    
                    -- Yeni verileri pencereye al
                    p13 <= unsigned(line_buf_2(wr_ptr)); 
                    p23 <= unsigned(line_buf_1(wr_ptr)); 
                    p33 <= unsigned(s_axis_tdata);       
                    
                    -- Bellege yaz
                    line_buf_2(wr_ptr) <= line_buf_1(wr_ptr);
                    line_buf_1(wr_ptr) <= s_axis_tdata;
                    
                    if wr_ptr = G_WIDTH - 1 then
                        wr_ptr <= 0;
                    else
                        wr_ptr <= wr_ptr + 1;
                    end if;
                end if;
                
                -- TLAST gelince sayaclari kesin olarak sifirla
                if s_axis_tlast = '1' then
                    byte_cnt <= (others => '0');
                    wr_ptr <= 0;
                else
                    byte_cnt <= byte_cnt + 1;
                end if;
            end if;
            
            -- ==========================================
            -- STAGE 2: Convolution (Carpma / Toplama)
            -- ==========================================
            valid_pipe(1)    <= valid_pipe(0);
            last_pipe(1)     <= last_pipe(0);
            user_pipe(1)     <= user_pipe(0);
            bypass_pipe(1)   <= bypass_pipe(0);
            raw_data_pipe(1) <= raw_data_pipe(0);
            
            gx_p <= resize(p13, 11) + (resize(p23, 11) sll 1) + resize(p33, 11);
            gx_n <= resize(p11, 11) + (resize(p21, 11) sll 1) + resize(p31, 11);
            gy_p <= resize(p11, 11) + (resize(p12, 11) sll 1) + resize(p13, 11);
            gy_n <= resize(p31, 11) + (resize(p32, 11) sll 1) + resize(p33, 11);
            
            -- ==========================================
            -- STAGE 3: Mutlak Deger
            -- ==========================================
            valid_pipe(2)    <= valid_pipe(1);
            last_pipe(2)     <= last_pipe(1);
            user_pipe(2)     <= user_pipe(1);
            bypass_pipe(2)   <= bypass_pipe(1);
            raw_data_pipe(2) <= raw_data_pipe(1);
            
            if gx_p > gx_n then gx_abs <= gx_p - gx_n; else gx_abs <= gx_n - gx_p; end if;
            if gy_p > gy_n then gy_abs <= gy_p - gy_n; else gy_abs <= gy_n - gy_p; end if;
            
            -- ==========================================
            -- STAGE 4: Final Toplami ve Senkronizasyon
            -- ==========================================
            valid_pipe(3)    <= valid_pipe(2);
            last_pipe(3)     <= last_pipe(2);
            user_pipe(3)     <= user_pipe(2);
            bypass_pipe(3)   <= bypass_pipe(2);
            raw_data_pipe(3) <= raw_data_pipe(2);
            
            g_sum <= resize(gx_abs, 12) + resize(gy_abs, 12);
            
        end if;
    end if;
end process;

-- ==========================================
-- ÇIKI? ATAMASI (Kombinasyonel MUX)
-- ==========================================
m_axis_tvalid <= valid_pipe(3);
m_axis_tlast  <= last_pipe(3);
m_axis_tuser  <= user_pipe(3);

m_axis_tdata <= raw_data_pipe(3) when bypass_pipe(3) = '1' else
                x"FF" when g_sum > to_unsigned(G_THRESHOLD, 12) else
                x"00";


end Behavioral;