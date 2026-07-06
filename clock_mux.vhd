library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

library UNISIM;
use UNISIM.VComponents.all;

entity clock_mux is
    Port ( clk_in_1 : in STD_LOGIC;
           clk_in_2 : in STD_LOGIC;
           sel : in STD_LOGIC;
           clk_out : out STD_LOGIC);
end clock_mux;

architecture Behavioral of clock_mux is


begin

BUFGMUX_inst : BUFGMUX
port map(
    I0 => clk_in_1,
    I1 => clk_in_2,
    S => sel,
    O => clk_out
);


end Behavioral;
