library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

entity reset_manager is
Port (
clk             : in  STD_LOGIC;
-- Eger kartta fiziksel bir tus yoksa bu pini BD'de '0' (Constant) yapin
ext_button_rst  : in  STD_LOGIC;

    -- Blok tasariminda ekleyecegimiz VIO IP'sinden gelecek sanal buton sinyali
    vio_rst_in      : in  STD_LOGIC; 
    
    -- Tum sisteme dagitilacak temizlenmis Aktif-Dusuk (Active-Low) Reset
    sys_reset_n     : out STD_LOGIC 
);


end reset_manager;

architecture Behavioral of reset_manager is

signal rst_shift_reg : std_logic_vector(3 downto 0) := (others => '1');
signal combined_rst  : std_logic;


begin

-- VIO'dan gelen sanal reset ile disaridaki fiziksel butonu birlestir.
combined_rst <= vio_rst_in or ext_button_rst;

-- Senkronizasyon (Metastability onleme ve sinyali uzatma)
process(clk)
begin
    if rising_edge(clk) then
        -- combined_rst '1' oldugunda shift_reg '0' dolar (Cunku sistem resetimiz aktif dusuk)
        if combined_rst = '1' then
            rst_shift_reg <= (others => '0');
        else
            -- Reset birakildiginda, '1' ler yavasca kaydirilir
            -- Bu, resetin cok kisa sureli "glitch" (parazit) olmasini engeller
            rst_shift_reg <= rst_shift_reg(2 downto 0) & '1';
        end if;
    end if;
end process;

sys_reset_n <= rst_shift_reg(3);


end Behavioral;