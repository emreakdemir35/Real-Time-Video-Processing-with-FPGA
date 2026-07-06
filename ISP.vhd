library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity isp_core is
Generic (
G_WIDTH     : integer := 640;
G_THRESHOLD : integer := 100
);
Port (
clk             : in STD_LOGIC;
reset           : in STD_LOGIC;

    -- VIO'dan Gelecek 3-Bit Filtre Seçim Sinyali
    -- "000" = Bypass (Normal)
    -- "001" = Sobel (Kenar Bulma)
    -- "010" = Gaussian (Blur)
    -- "011" = Multiplication (Gain / Parlaklik)
    -- "100" = Range Amplitude (Doku / Texture)
    -- "101" = Standard Deviation (MAD Approximation)
    filter_sel      : in STD_LOGIC_VECTOR(2 downto 0);

    s_axis_tdata    : in  STD_LOGIC_VECTOR(7 downto 0);
    s_axis_tvalid   : in  STD_LOGIC;
    s_axis_tlast    : in  STD_LOGIC;
    s_axis_tuser    : in  STD_LOGIC;
    s_axis_tready   : out STD_LOGIC;

    m_axis_tdata    : out STD_LOGIC_VECTOR(7 downto 0);
    m_axis_tvalid   : out STD_LOGIC;
    m_axis_tlast    : out STD_LOGIC;
    m_axis_tuser    : out STD_LOGIC;
    m_axis_tready   : in  STD_LOGIC
);


end isp_core;

architecture Behavioral of isp_core is

component sobel_filter is Generic ( G_WIDTH : integer; G_THRESHOLD : integer );
    Port ( clk, reset : in STD_LOGIC; s_axis_tdata : in STD_LOGIC_VECTOR(7 downto 0); s_axis_tvalid, s_axis_tlast, s_axis_tuser : in STD_LOGIC; s_axis_tready : out STD_LOGIC; m_axis_tdata : out STD_LOGIC_VECTOR(7 downto 0); m_axis_tvalid, m_axis_tlast, m_axis_tuser : out STD_LOGIC; m_axis_tready : in STD_LOGIC );
end component;

component gaussian_filter is Generic ( G_WIDTH : integer );
    Port ( clk, reset : in STD_LOGIC; s_axis_tdata : in STD_LOGIC_VECTOR(7 downto 0); s_axis_tvalid, s_axis_tlast, s_axis_tuser : in STD_LOGIC; s_axis_tready : out STD_LOGIC; m_axis_tdata : out STD_LOGIC_VECTOR(7 downto 0); m_axis_tvalid, m_axis_tlast, m_axis_tuser : out STD_LOGIC; m_axis_tready : in STD_LOGIC );
end component;

component mult_filter is Generic ( G_WIDTH : integer );
    Port ( clk, reset : in STD_LOGIC; s_axis_tdata : in STD_LOGIC_VECTOR(7 downto 0); s_axis_tvalid, s_axis_tlast, s_axis_tuser : in STD_LOGIC; s_axis_tready : out STD_LOGIC; m_axis_tdata : out STD_LOGIC_VECTOR(7 downto 0); m_axis_tvalid, m_axis_tlast, m_axis_tuser : out STD_LOGIC; m_axis_tready : in STD_LOGIC );
end component;

component range_filter is Generic ( G_WIDTH : integer );
    Port ( clk, reset : in STD_LOGIC; s_axis_tdata : in STD_LOGIC_VECTOR(7 downto 0); s_axis_tvalid, s_axis_tlast, s_axis_tuser : in STD_LOGIC; s_axis_tready : out STD_LOGIC; m_axis_tdata : out STD_LOGIC_VECTOR(7 downto 0); m_axis_tvalid, m_axis_tlast, m_axis_tuser : out STD_LOGIC; m_axis_tready : in STD_LOGIC );
end component;

component std_dev_filter is Generic ( G_WIDTH : integer );
    Port ( clk, reset : in STD_LOGIC; s_axis_tdata : in STD_LOGIC_VECTOR(7 downto 0); s_axis_tvalid, s_axis_tlast, s_axis_tuser : in STD_LOGIC; s_axis_tready : out STD_LOGIC; m_axis_tdata : out STD_LOGIC_VECTOR(7 downto 0); m_axis_tvalid, m_axis_tlast, m_axis_tuser : out STD_LOGIC; m_axis_tready : in STD_LOGIC );
end component;

signal sobel_s_tready, sobel_m_tvalid, sobel_m_tlast, sobel_m_tuser : std_logic; signal sobel_m_tdata : std_logic_vector(7 downto 0);
signal gauss_s_tready, gauss_m_tvalid, gauss_m_tlast, gauss_m_tuser : std_logic; signal gauss_m_tdata : std_logic_vector(7 downto 0);
signal mult_s_tready, mult_m_tvalid, mult_m_tlast, mult_m_tuser : std_logic; signal mult_m_tdata : std_logic_vector(7 downto 0);
signal range_s_tready, range_m_tvalid, range_m_tlast, range_m_tuser : std_logic; signal range_m_tdata : std_logic_vector(7 downto 0);
signal std_s_tready, std_m_tvalid, std_m_tlast, std_m_tuser : std_logic; signal std_m_tdata : std_logic_vector(7 downto 0);


begin

inst_sobel: sobel_filter generic map (G_WIDTH => G_WIDTH, G_THRESHOLD => G_THRESHOLD) port map ( clk => clk, reset => reset, s_axis_tdata => s_axis_tdata, s_axis_tvalid => s_axis_tvalid, s_axis_tlast => s_axis_tlast, s_axis_tuser => s_axis_tuser, s_axis_tready => sobel_s_tready, m_axis_tdata => sobel_m_tdata, m_axis_tvalid => sobel_m_tvalid, m_axis_tlast => sobel_m_tlast, m_axis_tuser => sobel_m_tuser, m_axis_tready => m_axis_tready );
inst_gauss: gaussian_filter generic map (G_WIDTH => G_WIDTH) port map ( clk => clk, reset => reset, s_axis_tdata => s_axis_tdata, s_axis_tvalid => s_axis_tvalid, s_axis_tlast => s_axis_tlast, s_axis_tuser => s_axis_tuser, s_axis_tready => gauss_s_tready, m_axis_tdata => gauss_m_tdata, m_axis_tvalid => gauss_m_tvalid, m_axis_tlast => gauss_m_tlast, m_axis_tuser => gauss_m_tuser, m_axis_tready => m_axis_tready );
inst_mult: mult_filter generic map (G_WIDTH => G_WIDTH) port map ( clk => clk, reset => reset, s_axis_tdata => s_axis_tdata, s_axis_tvalid => s_axis_tvalid, s_axis_tlast => s_axis_tlast, s_axis_tuser => s_axis_tuser, s_axis_tready => mult_s_tready, m_axis_tdata => mult_m_tdata, m_axis_tvalid => mult_m_tvalid, m_axis_tlast => mult_m_tlast, m_axis_tuser => mult_m_tuser, m_axis_tready => m_axis_tready );
inst_range: range_filter generic map (G_WIDTH => G_WIDTH) port map ( clk => clk, reset => reset, s_axis_tdata => s_axis_tdata, s_axis_tvalid => s_axis_tvalid, s_axis_tlast => s_axis_tlast, s_axis_tuser => s_axis_tuser, s_axis_tready => range_s_tready, m_axis_tdata => range_m_tdata, m_axis_tvalid => range_m_tvalid, m_axis_tlast => range_m_tlast, m_axis_tuser => range_m_tuser, m_axis_tready => m_axis_tready );
inst_std: std_dev_filter generic map (G_WIDTH => G_WIDTH) port map ( clk => clk, reset => reset, s_axis_tdata => s_axis_tdata, s_axis_tvalid => s_axis_tvalid, s_axis_tlast => s_axis_tlast, s_axis_tuser => s_axis_tuser, s_axis_tready => std_s_tready, m_axis_tdata => std_m_tdata, m_axis_tvalid => std_m_tvalid, m_axis_tlast => std_m_tlast, m_axis_tuser => std_m_tuser, m_axis_tready => m_axis_tready );

-- G?R?? YÖNLEND?RMES?
s_axis_tready <= sobel_s_tready when filter_sel = "001" else
                 gauss_s_tready when filter_sel = "010" else
                 mult_s_tready  when filter_sel = "011" else
                 range_s_tready when filter_sel = "100" else
                 std_s_tready   when filter_sel = "101" else
                 m_axis_tready; 

-- ÇIKI? YÖNLEND?RMES?
m_axis_tdata  <= sobel_m_tdata  when filter_sel = "001" else
                 gauss_m_tdata  when filter_sel = "010" else
                 mult_m_tdata   when filter_sel = "011" else
                 range_m_tdata  when filter_sel = "100" else
                 std_m_tdata    when filter_sel = "101" else
                 s_axis_tdata;

m_axis_tvalid <= sobel_m_tvalid when filter_sel = "001" else
                 gauss_m_tvalid when filter_sel = "010" else
                 mult_m_tvalid  when filter_sel = "011" else
                 range_m_tvalid when filter_sel = "100" else
                 std_m_tvalid   when filter_sel = "101" else
                 s_axis_tvalid;

m_axis_tlast  <= sobel_m_tlast  when filter_sel = "001" else
                 gauss_m_tlast  when filter_sel = "010" else
                 mult_m_tlast   when filter_sel = "011" else
                 range_m_tlast  when filter_sel = "100" else
                 std_m_tlast    when filter_sel = "101" else
                 s_axis_tlast;

m_axis_tuser  <= sobel_m_tuser  when filter_sel = "001" else
                 gauss_m_tuser  when filter_sel = "010" else
                 mult_m_tuser   when filter_sel = "011" else
                 range_m_tuser  when filter_sel = "100" else
                 std_m_tuser    when filter_sel = "101" else
                 s_axis_tuser;


end Behavioral;