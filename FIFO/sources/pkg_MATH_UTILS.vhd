-- ============================================================================
--  File        : pkg_MATHS_UTILS.vhd
--  Author      : Etienne BLAYE
--  Description : Fonction de bases 
--  Function    : Implémente des fonction utilisable dans différents projets
--  Date        : 15/10/2025
--  Version     : 1A
--
-- 	Copyright (c) 2025 Etienne BLAYE
-- ============================================================================
--  Dependencies: NA
--  Notes       : NA
-- ============================================================================

library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

package pkg_math_utils is
  -- Fonction synthétisable pour calculer ceil(log2(n))
  function log2(n : natural) return natural;
end package pkg_math_utils;

package body pkg_math_utils is

  function log2(n : natural) return natural is
    variable res : natural := 0;
    variable v   : natural := 1;
  begin
    -- Protéger le cas n <= 1
    if n <= 1 then
      return 1;  -- on force au moins 1 bit
    end if;

    while v < n loop
      v   := v * 2;
      res := res + 1;
    end loop;

    return res;
  end function;

end package body pkg_math_utils;
