library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity reset_manager is
Port (
clk             : in  STD_LOGIC;
-- Kart uzerindeki fiziksel buton (Varsa baglayin, yoksa '0' verin)
ext_button_rst  : in  STD_LOGIC;

    -- Tum sisteme dagitilacak temizlenmis Aktif-Dü?ük (Active-Low) Reset
    sys_reset_n     : out STD_LOGIC 
);


end reset_manager;

architecture Behavioral of reset_manager is

-- VIO Component Tanimlamasi (Vivado IP Catalog'dan olusturulan)
COMPONENT vio_0
  PORT (
    clk : IN STD_LOGIC;
    probe_out0 : OUT STD_LOGIC_VECTOR(0 DOWNTO 0)
  );
END COMPONENT;

signal vio_rst_out : std_logic_vector(0 downto 0);

-- Senkronizasyon ve Debounce icin registerlar
signal rst_shift_reg : std_logic_vector(3 downto 0) := (others => '1');
signal combined_rst  : std_logic;


begin

-- VIO IP'sini cagiriyoruz
-- Vivado Hardware Manager uzerinden bu probu '1' yaptiginizda reset tetiklenir.
vio_inst : vio_0
  PORT MAP (
    clk => clk,
    probe_out0 => vio_rst_out
  );

-- VIO'dan gelen sanal reset ile disaridaki fiziksel butonu (aktif yuksek kabul ediyoruz) birlestir.
-- Iki butondan birine basilirsa reset sinyali '1' olur.
combined_rst <= vio_rst_out(0) or ext_button_rst;

-- Senkronizasyon (Metastability onleme)
process(clk)
begin
    if rising_edge(clk) then
        -- combined_rst '1' oldugunda shift_reg '0' dolar (Cunku sistem resetimiz aktif dusuk)
        if combined_rst = '1' then
            rst_shift_reg <= (others => '0');
        else
            -- Reset birakildiginda, '1' ler yavasca shift edilir
            -- Bu, resetin cok kisa sureli "glitch" olmasini engeller
            rst_shift_reg <= rst_shift_reg(2 downto 0) & '1';
        end if;
    end if;
end process;

-- En guvenli son pini sisteme ver
sys_reset_n <= rst_shift_reg(3);


end Behavioral;