library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity std_dev_filter is
Generic ( G_WIDTH : integer := 640 );
Port (
clk, reset : in STD_LOGIC;
s_axis_tdata  : in STD_LOGIC_VECTOR(7 downto 0); s_axis_tvalid : in STD_LOGIC;
s_axis_tlast  : in STD_LOGIC; s_axis_tuser  : in STD_LOGIC; s_axis_tready : out STD_LOGIC;
m_axis_tdata  : out STD_LOGIC_VECTOR(7 downto 0); m_axis_tvalid : out STD_LOGIC;
m_axis_tlast  : out STD_LOGIC; m_axis_tuser  : out STD_LOGIC; m_axis_tready : in STD_LOGIC
);
end std_dev_filter;

architecture Behavioral of std_dev_filter is
type line_buffer_type is array (0 to G_WIDTH-1) of std_logic_vector(7 downto 0);
signal line_buf_1, line_buf_2 : line_buffer_type := (others => (others => '0'));
signal wr_ptr : integer range 0 to G_WIDTH-1 := 0;
signal byte_cnt : unsigned(15 downto 0) := (others => '0');

-- Pipeline Shift Registers (Derin Pipeline)
signal valid_pipe, last_pipe, user_pipe, bypass_pipe : std_logic_vector(6 downto 0) := (others => '0');

-- HATANIN DÜZELT?LD??? YER: (0 to 6) yerine (6 downto 0) yap?ld?.
type delay_pipe_t is array (6 downto 0) of std_logic_vector(7 downto 0);
signal raw_data_pipe : delay_pipe_t := (others => (others => '0'));

-- Pencere Gecikmeleri (Ortalama cikarilirken piksellerin kaybolmamasi icin)
type window_t is array (0 to 2) of unsigned(7 downto 0);
signal p11, p12, p13, p21, p22, p23, p31, p32, p33 : window_t := (others => (others => '0'));

signal sum_r1, sum_r2, sum_r3 : unsigned(9 downto 0) := (others => '0');
signal total_sum : unsigned(11 downto 0) := (others => '0');
signal mean_val  : unsigned(7 downto 0)  := (others => '0');

signal mad_r1, mad_r2, mad_r3 : unsigned(9 downto 0) := (others => '0');
signal total_mad : unsigned(11 downto 0) := (others => '0');
signal final_out : unsigned(7 downto 0)  := (others => '0');

function f_abs_diff(a, b : unsigned) return unsigned is
begin if a > b then return a - b; else return b - a; end if; end function;


begin
s_axis_tready <= m_axis_tready;

process(clk)
begin
    if rising_edge(clk) then
        if reset = '0' then
            wr_ptr <= 0; byte_cnt <= (others => '0'); valid_pipe <= (others => '0');
        elsif m_axis_tready = '1' then
            
            -- Pipeline Senkronizasyonu (Art?k sorunsuz çal??acak)
            valid_pipe(6 downto 1) <= valid_pipe(5 downto 0); valid_pipe(0) <= s_axis_tvalid;
            last_pipe(6 downto 1)  <= last_pipe(5 downto 0);  last_pipe(0)  <= s_axis_tlast;
            user_pipe(6 downto 1)  <= user_pipe(5 downto 0);  user_pipe(0)  <= s_axis_tuser;
            bypass_pipe(6 downto 1)<= bypass_pipe(5 downto 0);
            raw_data_pipe(6 downto 1) <= raw_data_pipe(5 downto 0); raw_data_pipe(0) <= s_axis_tdata;
            
            -- Pikselleri Geciktir (Mean hesaplanana kadar elde tutmak icin)
            for i in 1 to 2 loop
                p11(i) <= p11(i-1); p12(i) <= p12(i-1); p13(i) <= p13(i-1);
                p21(i) <= p21(i-1); p22(i) <= p22(i-1); p23(i) <= p23(i-1);
                p31(i) <= p31(i-1); p32(i) <= p32(i-1); p33(i) <= p33(i-1);
            end loop;

            if s_axis_tvalid = '1' then
                if byte_cnt < 4 then bypass_pipe(0) <= '1';
                else
                    bypass_pipe(0) <= '0';
                    p11(0) <= p12(0); p12(0) <= p13(0); p21(0) <= p22(0); p22(0) <= p23(0); p31(0) <= p32(0); p32(0) <= p33(0);
                    p13(0) <= unsigned(line_buf_2(wr_ptr)); p23(0) <= unsigned(line_buf_1(wr_ptr)); p33(0) <= unsigned(s_axis_tdata);
                    line_buf_2(wr_ptr) <= line_buf_1(wr_ptr); line_buf_1(wr_ptr) <= s_axis_tdata;
                    if wr_ptr = G_WIDTH - 1 then wr_ptr <= 0; else wr_ptr <= wr_ptr + 1; end if;
                end if;
                if s_axis_tlast = '1' then byte_cnt <= (others => '0'); wr_ptr <= 0; else byte_cnt <= byte_cnt + 1; end if;
            end if;
            
            -- STAGE 2: Satirlari Topla
            sum_r1 <= resize(p11(0), 10) + resize(p12(0), 10) + resize(p13(0), 10);
            sum_r2 <= resize(p21(0), 10) + resize(p22(0), 10) + resize(p23(0), 10);
            sum_r3 <= resize(p31(0), 10) + resize(p32(0), 10) + resize(p33(0), 10);
            
            -- STAGE 3: Toplam 9 Piksel (Max 2295)
            total_sum <= resize(sum_r1, 12) + resize(sum_r2, 12) + resize(sum_r3, 12);
            
            -- STAGE 4: Ortalama Bul (total_sum / 9) -> Yaklasik: (total_sum * 29) >> 8
            mean_val <= resize((total_sum * 29) srl 8, 8);
            
            -- STAGE 5: Mean Absolute Deviation (MAD) Satir Toplamlari
            -- pXX(2) kullaniyoruz cunku mean 3 clock sonra hazir oldu
            mad_r1 <= resize(f_abs_diff(p11(2), mean_val), 10) + resize(f_abs_diff(p12(2), mean_val), 10) + resize(f_abs_diff(p13(2), mean_val), 10);
            mad_r2 <= resize(f_abs_diff(p21(2), mean_val), 10) + resize(f_abs_diff(p22(2), mean_val), 10) + resize(f_abs_diff(p23(2), mean_val), 10);
            mad_r3 <= resize(f_abs_diff(p31(2), mean_val), 10) + resize(f_abs_diff(p32(2), mean_val), 10) + resize(f_abs_diff(p33(2), mean_val), 10);
            
            -- STAGE 6: Total MAD
            total_mad <= resize(mad_r1, 12) + resize(mad_r2, 12) + resize(mad_r3, 12);
            
            -- STAGE 7: Final Cikis (Total MAD / 9)
            final_out <= resize((total_mad * 29) srl 8, 8);
            
        end if;
    end if;
end process;

m_axis_tvalid <= valid_pipe(6); m_axis_tlast <= last_pipe(6); m_axis_tuser <= user_pipe(6);
m_axis_tdata <= raw_data_pipe(6) when bypass_pipe(6) = '1' else std_logic_vector(final_out);


end Behavioral;