-- STREAMING_CHUNK: Kütüphaneler ve Arayüz Tan?m?
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity gaussian_filter is
Generic (
G_WIDTH : integer := 640
);
Port (
clk             : in STD_LOGIC;
reset           : in STD_LOGIC;

    -- Giris (FIFO'dan veya Parser'dan gelen)
    s_axis_tdata    : in  STD_LOGIC_VECTOR(7 downto 0);
    s_axis_tvalid   : in  STD_LOGIC;
    s_axis_tlast    : in  STD_LOGIC;
    s_axis_tuser    : in  STD_LOGIC;
    s_axis_tready   : out STD_LOGIC;
    
    -- Cikis (Width Converter veya MUX'a giden)
    m_axis_tdata    : out STD_LOGIC_VECTOR(7 downto 0);
    m_axis_tvalid   : out STD_LOGIC;
    m_axis_tlast    : out STD_LOGIC;
    m_axis_tuser    : out STD_LOGIC;
    m_axis_tready   : in  STD_LOGIC
);


end gaussian_filter;

architecture Behavioral of gaussian_filter is

-- STREAMING_CHUNK: BRAM Bellek ve Sinyal Tanimlamalari
-- 2 Satirlik BRAM Line Buffers (3x3 pencere olusturmak icin)
type line_buffer_type is array (0 to G_WIDTH-1) of std_logic_vector(7 downto 0);
signal line_buf_1 : line_buffer_type := (others => (others => '0'));
signal line_buf_2 : line_buffer_type := (others => (others => '0'));

signal wr_ptr   : integer range 0 to G_WIDTH-1 := 0;
signal byte_cnt : unsigned(15 downto 0) := (others => '0');

-- 3x3 Piksel Penceresi
signal p11, p12, p13 : unsigned(7 downto 0) := (others => '0');
signal p21, p22, p23 : unsigned(7 downto 0) := (others => '0');
signal p31, p32, p33 : unsigned(7 downto 0) := (others => '0');

-- Pipeline (Boru Hatti) Senkronizasyon Kaydedicileri
signal valid_pipe  : std_logic_vector(3 downto 0) := (others => '0');
signal last_pipe   : std_logic_vector(3 downto 0) := (others => '0');
signal user_pipe   : std_logic_vector(3 downto 0) := (others => '0');
signal bypass_pipe : std_logic_vector(3 downto 0) := (others => '0');

-- Frame/Line Header (Baslik) baytlarini islemden gecirmeden aktarmak icin
type delay_pipe_t is array (0 to 3) of std_logic_vector(7 downto 0);
signal raw_data_pipe : delay_pipe_t := (others => (others => '0'));

-- Gaussian Matematiksel Toplamlari
signal sum_row1, sum_row2, sum_row3 : unsigned(11 downto 0) := (others => '0');
signal total_sum                    : unsigned(11 downto 0) := (others => '0');


begin

-- Kilitlenme Korumasi: Sonraki modul (downstream) hazirsa, biz de haziriz
s_axis_tready <= m_axis_tready;


-- STREAMING_CHUNK: Stage 1 - Piksel Penceresi ve Bellek Kaydirma
process(clk)
begin
if rising_edge(clk) then
if reset = '0' then
wr_ptr <= 0;
byte_cnt <= (others => '0');
valid_pipe <= (others => '0');

        -- Emniyet Subabi: Eger ilerisi tikaliysa (tready=0) hicbir piksell isleme, bekle!
        elsif m_axis_tready = '1' then
            
            valid_pipe(0)    <= s_axis_tvalid;
            last_pipe(0)     <= s_axis_tlast;
            user_pipe(0)     <= s_axis_tuser;
            raw_data_pipe(0) <= s_axis_tdata;
            
            if s_axis_tvalid = '1' then
                -- Ilk 4 bayt (Frame ID ve Line ID) matris islemine girmez, bypass edilir
                if byte_cnt < 4 then
                    bypass_pipe(0) <= '1';
                else
                    bypass_pipe(0) <= '0';
                    
                    -- Pikselleri 1 sutun saga kaydir
                    p11 <= p12; p12 <= p13;
                    p21 <= p22; p22 <= p23;
                    p31 <= p32; p32 <= p33;
                    
                    -- BRAM'den ve giristen yeni pikselleri pencereye al
                    p13 <= unsigned(line_buf_2(wr_ptr)); 
                    p23 <= unsigned(line_buf_1(wr_ptr)); 
                    p33 <= unsigned(s_axis_tdata);       
                    
                    -- BRAM line buffer'lari guncelle (Eskiyi uste tasi, yeniyi alta yaz)
                    line_buf_2(wr_ptr) <= line_buf_1(wr_ptr);
                    line_buf_1(wr_ptr) <= s_axis_tdata;
                    
                    if wr_ptr = G_WIDTH - 1 then
                        wr_ptr <= 0;
                    else
                        wr_ptr <= wr_ptr + 1;
                    end if;
                end if;
                
                if s_axis_tlast = '1' then
                    byte_cnt <= (others => '0');
                    wr_ptr <= 0;
                else
                    byte_cnt <= byte_cnt + 1;
                end if;
            end if;


-- STREAMING_CHUNK: Stage 2 - A??rl?kl? Çarpma (Bit Kayd?rma ile)
valid_pipe(1)    <= valid_pipe(0);
last_pipe(1)     <= last_pipe(0);
user_pipe(1)     <= user_pipe(0);
bypass_pipe(1)   <= bypass_pipe(0);
raw_data_pipe(1) <= raw_data_pipe(0);

            -- DSP kullanmadan carpma islemi: 
            -- sll 1 (Sola 1 bit kaydir) = x 2 ile carp
            -- sll 2 (Sola 2 bit kaydir) = x 4 ile carp
            sum_row1 <= resize(p11, 12) + (resize(p12, 12) sll 1) + resize(p13, 12);
            sum_row2 <= (resize(p21, 12) sll 1) + (resize(p22, 12) sll 2) + (resize(p23, 12) sll 1);
            sum_row3 <= resize(p31, 12) + (resize(p32, 12) sll 1) + resize(p33, 12);


-- STREAMING_CHUNK: Stage 3 - Final Toplami ve Ç?k??
valid_pipe(2)    <= valid_pipe(1);
last_pipe(2)     <= last_pipe(1);
user_pipe(2)     <= user_pipe(1);
bypass_pipe(2)   <= bypass_pipe(1);
raw_data_pipe(2) <= raw_data_pipe(1);

            -- Tum satirlari topla (Maksimum 255 * 16 = 4080 olabilir, 12 bit icine sigar)
            total_sum <= sum_row1 + sum_row2 + sum_row3;
            
            valid_pipe(3)    <= valid_pipe(2);
            last_pipe(3)     <= last_pipe(2);
            user_pipe(3)     <= user_pipe(2);
            bypass_pipe(3)   <= bypass_pipe(2);
            raw_data_pipe(3) <= raw_data_pipe(2);
            
        end if;
    end if;
end process;

-- ==========================================
-- ÇIKI? ATAMASI (Kombinasyonel MUX)
-- ==========================================
m_axis_tvalid <= valid_pipe(3);
m_axis_tlast  <= last_pipe(3);
m_axis_tuser  <= user_pipe(3);

-- Eger bayt 4-byte'lik paket basligi ise (bypass = 1) orijinal veriyi dokunmadan gonder.
-- Degilse 16'ya bolme islemini sag bitleri keserek yap (total_sum'in ust 8 bitini al)
m_axis_tdata <= raw_data_pipe(3) when bypass_pipe(3) = '1' else
                std_logic_vector(total_sum(11 downto 4));


end Behavioral;