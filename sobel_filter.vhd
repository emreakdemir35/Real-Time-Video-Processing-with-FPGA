library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity sobel_filter is
    Generic (
        G_WIDTH     : integer := 640;
        G_THRESHOLD : integer := 100 -- Kenar alg?lama hassasiyeti (0-255 aras?)
    );
    Port (
        clk             : in STD_LOGIC;
        reset           : in STD_LOGIC;
        
        -- Giri? Video Ak??? (UDP Parser'dan gelen)
        s_axis_tdata    : in  STD_LOGIC_VECTOR(7 downto 0);
        s_axis_tvalid   : in  STD_LOGIC;
        s_axis_tlast    : in  STD_LOGIC;
        s_axis_tuser    : in  STD_LOGIC;
        s_axis_tready   : out STD_LOGIC;
        
        -- Ç?k?? Video Ak??? (RTP Packetizer'a giden)
        m_axis_tdata    : out STD_LOGIC_VECTOR(7 downto 0);
        m_axis_tvalid   : out STD_LOGIC;
        m_axis_tlast    : out STD_LOGIC;
        m_axis_tuser    : out STD_LOGIC;
        m_axis_tready   : in  STD_LOGIC
    );
end sobel_filter;

architecture Behavioral of sobel_filter is

    -- Line Buffer (Sat?r Tamponu) Tan?mlamalar?
    -- Vivado bu yap?lar? otomatik olarak Block RAM (BRAM) olarak sentezleyecektir.
    type line_buffer_type is array (0 to G_WIDTH-1) of std_logic_vector(7 downto 0);
    signal line_buf_1 : line_buffer_type := (others => (others => '0'));
    signal line_buf_2 : line_buffer_type := (others => (others => '0'));
    
    signal wr_ptr : integer range 0 to G_WIDTH-1 := 0;

    -- 3x3 Sobel Penceresi Pikselleri
    signal p11, p12, p13 : unsigned(7 downto 0) := (others => '0');
    signal p21, p22, p23 : unsigned(7 downto 0) := (others => '0');
    signal p31, p32, p33 : unsigned(7 downto 0) := (others => '0');

    -- Pipeline (Gecikme) Sinyalleri
    -- Veri i?lenirken TLAST ve TUSER sinyallerinin kaybolmamas? için veriyle ayn? oranda geciktirilmeli
    signal valid_pipe : std_logic_vector(3 downto 0) := (others => '0');
    signal last_pipe  : std_logic_vector(3 downto 0) := (others => '0');
    signal user_pipe  : std_logic_vector(3 downto 0) := (others => '0');

    -- Matematiksel Hesaplama Sinyalleri
    signal gx_p, gx_n, gy_p, gy_n : unsigned(10 downto 0) := (others => '0');
    signal gx_abs, gy_abs         : unsigned(10 downto 0) := (others => '0');
    signal g_sum                  : unsigned(11 downto 0) := (others => '0');

begin

    -- Basit olmas? ad?na, filtre her zaman veri almaya haz?rd?r (E?er ç?k?? da haz?rsa)
    s_axis_tready <= m_axis_tready;

    process(clk)
    begin
        if rising_edge(clk) then
            if reset = '0' then
                wr_ptr <= 0;
                valid_pipe <= (others => '0');
                last_pipe <= (others => '0');
                user_pipe <= (others => '0');
                m_axis_tvalid <= '0';
            elsif (s_axis_tvalid = '1' and m_axis_tready = '1') then
                
                -- ==========================================
                -- STAGE 1: Line Buffer ve 3x3 Pencere Güncellemesi
                -- ==========================================
                
                -- Sütunlar? sola kayd?r
                p11 <= p12; p12 <= p13;
                p21 <= p22; p22 <= p23;
                p31 <= p32; p32 <= p33;
                
                -- Yeni pikselleri pencerenin sa? sütununa yükle
                p13 <= unsigned(line_buf_2(wr_ptr)); -- En eski sat?r (Üst)
                p23 <= unsigned(line_buf_1(wr_ptr)); -- Ortadaki sat?r
                p33 <= unsigned(s_axis_tdata);       -- En yeni sat?r (Alt - Gelen Veri)
                
                -- Line Buffer'lar? kayd?r/güncelle
                line_buf_2(wr_ptr) <= line_buf_1(wr_ptr);
                line_buf_1(wr_ptr) <= s_axis_tdata;
                
                -- Yazma/Okuma i?aretçisini güncelle
                if (s_axis_tlast = '1') then
                    wr_ptr <= 0;
                else
                    if wr_ptr = G_WIDTH - 1 then
                        wr_ptr <= 0;
                    else
                        wr_ptr <= wr_ptr + 1;
                    end if;
                end if;

                -- ==========================================
                -- STAGE 2: Convolution (Gx ve Gy Pozitif/Negatif K?s?mlar?)
                -- DSP kullanmamak için çarpma i?lemleri sola kayd?rma (shift) ile yap?ld?.
                -- ==========================================
                
                -- Gx = (p13 + 2*p23 + p33) - (p11 + 2*p21 + p31)
                gx_p <= resize(p13, 11) + (resize(p23, 11) sll 1) + resize(p33, 11);
                gx_n <= resize(p11, 11) + (resize(p21, 11) sll 1) + resize(p31, 11);
                
                -- Gy = (p11 + 2*p12 + p13) - (p31 + 2*p32 + p33)
                gy_p <= resize(p11, 11) + (resize(p12, 11) sll 1) + resize(p13, 11);
                gy_n <= resize(p31, 11) + (resize(p32, 11) sll 1) + resize(p33, 11);

                -- ==========================================
                -- STAGE 3: Mutlak De?er (Absolute Value)
                -- ==========================================
                if gx_p > gx_n then gx_abs <= gx_p - gx_n; else gx_abs <= gx_n - gx_p; end if;
                if gy_p > gy_n then gy_abs <= gy_p - gy_n; else gy_abs <= gy_n - gy_p; end if;

                -- ==========================================
                -- STAGE 4: Toplama ve E?ikleme (Thresholding)
                -- ==========================================
                g_sum <= resize(gx_abs, 12) + resize(gy_abs, 12);

                if g_sum > to_unsigned(G_THRESHOLD, 12) then
                    m_axis_tdata <= x"FF"; -- 255 (Beyaz, Kenar bulundu)
                else
                    m_axis_tdata <= x"00"; -- 0 (Siyah, Zemin)
                end if;

                -- ==========================================
                -- Sinyal Geciktirme (Pipeline Shift Registers)
                -- ==========================================
                -- ??lem 4 clock cycle sürdü?ü için TLAST ve TUSER sinyallerini de 4 cycle bekletiyoruz.
                valid_pipe <= valid_pipe(2 downto 0) & s_axis_tvalid;
                last_pipe  <= last_pipe(2 downto 0)  & s_axis_tlast;
                user_pipe  <= user_pipe(2 downto 0)  & s_axis_tuser;
                
            else
                -- Veri akmad???nda aradaki valid pipe'? temizle
                valid_pipe <= valid_pipe(2 downto 0) & '0';
            end if;
            
            -- Ç?k?? sinyallerini pipe'?n sonundan al
            m_axis_tvalid <= valid_pipe(3);
            m_axis_tlast  <= last_pipe(3);
            m_axis_tuser  <= user_pipe(3);
            
        end if;
    end process;

end Behavioral;