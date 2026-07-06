library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;



entity video_features is
Port ( 
        clk             : in STD_LOGIC;
        rst_n              : in std_logic;
        i_width            : in unsigned(15 downto 0);
        i_fps              : in unsigned(15 downto 0);
        i_height           : in unsigned(15 downto 0);
        i_packets_per_line : out unsigned (7 downto 0);
        i_timestamp_inc    : out unsigned (31 downto 0)
    );
end video_features;

architecture Behavioral of video_features is

begin
    process(clk)
        begin
            if rising_edge(clk) then
                if rst_n = '0' then 
                    i_packets_per_line <= to_unsigned(3,8); -- varsay?lan 1080p
                else
                    if i_width = to_unsigned(3840,16) then -- 4k(3840x2160)
                        i_packets_per_line <= to_unsigned(6,8);
                    elsif i_width = to_unsigned(2560,16) then -- 2k(2560x1440)
                        i_packets_per_line <= to_unsigned(4,8);
                    elsif i_width = to_unsigned(1920,16) then -- 1080p Full HD(1920x1080)
                        i_packets_per_line <= to_unsigned(3,8);
                    elsif i_width = to_unsigned(1280,16) then --720p (1280x720)
                        i_packets_per_line <= to_unsigned(2,8);
                    elsif i_width = to_unsigned(640,16) then --360p (640x360)
                        i_packets_per_line <= to_unsigned(1,8);
                    else
                        i_packets_per_line <= to_unsigned(3,8);
                    end if;
                  end if;
                 end if;          
                end process;
process(clk)
    begin
      if rising_edge(clk) then
         if rst_n = '0' then 
             i_timestamp_inc <= to_unsigned(1500,32);-- varsay?lan 60 fps
         else
            if i_fps = to_unsigned(30,8) then
                i_timestamp_inc <= to_unsigned(3000,32);
            elsif i_fps = to_unsigned(60,8) then
                i_timestamp_inc <= to_unsigned(1500,32);
            elsif i_fps = to_unsigned(120,8) then
                i_timestamp_inc <= to_unsigned(750,32);
            elsif i_fps = to_unsigned(240,8) then
                i_timestamp_inc <= to_unsigned(375,32);
            end if;
           end if;
          end if;
          end process;
end Behavioral;
