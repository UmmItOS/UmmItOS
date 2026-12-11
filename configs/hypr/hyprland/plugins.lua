local vkfix = hl.plugin.csgo_vulkan_fix
if vkfix ~= nil then
    vkfix.vkfix_app({ app = "cs2", w = 1920, h = 1200 })
    hl.config({
        plugin = {
            csgo_vulkan_fix = {
                fix_mouse = true,
            },
        },
    })
end
