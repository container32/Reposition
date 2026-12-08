var BASE = "/addons/by-id/me.container32.Reposition/addon-devel";

var from_fps = func(fps, unit) {
  if (unit == "m/s")
    return fps * FT2M;
  if (unit == "kt")
    return fps * FT2M * (3600.0 / 1852.0);
  if (unit == "km/h")
    return fps * FT2M * 3.6;
  if (unit == "ft/min")
    return fps * 60.0;
  return fps;
};

var to_fps = func(val, unit) {
    if (unit == "m/s")
        return val * M2FT;
    if (unit == "kt")
        return val * (1852.0 / 3600.0) * M2FT;
    if (unit == "km/h")
        return val * (1000.0 / 3600.0) * M2FT;
    if (unit == "ft/min")
        return val / 60.0;
    return val;
};

var air_density_ratio = func(alt_ft) {
    if (alt_ft <= 36089.24)
        return math.pow(1.0 - 6.8755856e-6 * alt_ft, 4.255876);
    return 0.297075 * math.exp(-(alt_ft - 36089.24) / 20806.7);
};

var speed_to_tas_fps = func(val, unit, stype) {
    var v_fps = to_fps(val, unit);
    if (stype == "CAS") {
        var alt_ft = getprop("/position/altitude-ft") or 0.0;
        var sigma = air_density_ratio(alt_ft);
        if (sigma > 1e-6)
            v_fps = v_fps / math.sqrt(sigma);
    }
    return v_fps;
};

var body_to_ned = func(u, v, w) {
    var phi = (getprop("/orientation/roll-deg") or 0.0) * D2R;
    var theta = (getprop("/orientation/pitch-deg") or 0.0) * D2R;
    var psi = (getprop("/orientation/heading-deg") or 0.0) * D2R;

    var cphi = math.cos(phi);   var sphi = math.sin(phi);
    var cthe = math.cos(theta); var sthe = math.sin(theta);
    var cpsi = math.cos(psi);   var spsi = math.sin(psi);

    var x2 = u;
    var y2 = v * cphi - w * sphi;
    var z2 = v * sphi + w * cphi;

    var x1 = x2 * cthe + z2 * sthe;
    var y1 = y2;
    var z1 = -x2 * sthe + z2 * cthe;

    return [
        x1 * cpsi - y1 * spsi,
        x1 * spsi + y1 * cpsi,
        z1
    ];
};

var ned_to_body = func(vn, ve, vd) {
    var phi = (getprop("/orientation/roll-deg") or 0.0) * D2R;
    var theta = (getprop("/orientation/pitch-deg") or 0.0) * D2R;
    var psi = (getprop("/orientation/heading-deg") or 0.0) * D2R;

    var cphi = math.cos(phi);   var sphi = math.sin(phi);
    var cthe = math.cos(theta); var sthe = math.sin(theta);
    var cpsi = math.cos(psi);   var spsi = math.sin(psi);

    var x1 = vn * cpsi + ve * spsi;
    var y1 = -vn * spsi + ve * cpsi;
    var z1 = vd;

    var x2 = x1 * cthe - z1 * sthe;
    var y2 = y1;
    var z2 = x1 * sthe + z1 * cthe;

    return [
        x2,
        y2 * cphi + z2 * sphi,
        -y2 * sphi + z2 * cphi
    ];
};

var get_ned_vel = func() {
    return body_to_ned(
        getprop("/velocities/uBody-fps") or 0.0,
        getprop("/velocities/vBody-fps") or 0.0,
        getprop("/velocities/wBody-fps") or 0.0
    );
};

var set_ned_vel = func(vn, ve, vd) {
    var b = ned_to_body(vn, ve, vd);
    setprop("/velocities/uBody-fps", b[0]);
    setprop("/velocities/vBody-fps", b[1]);
    setprop("/velocities/wBody-fps", b[2]);
};

var get_wind_ned = func() {
    return [
        -(getprop("/environment/wind-from-north-fps") or 0.0),
        -(getprop("/environment/wind-from-east-fps") or 0.0),
        -(getprop("/environment/wind-from-down-fps") or 0.0)
    ];
};


var sync_from_aircraft = func() {
    var alt_ft = getprop("/position/altitude-ft") or 0.0;
    var alt_unit = getprop(BASE ~ "/position/altitude-unit") or "ft";
    setprop(BASE ~ "/position/altitude-value",
        sprintf("%.1f", (alt_unit == "m") ? (alt_ft * FT2M) : alt_ft));
    setprop(BASE ~ "/position/latitude-deg",
        sprintf("%.6f", getprop("/position/latitude-deg") or 0.0));
    setprop(BASE ~ "/position/longitude-deg",
        sprintf("%.6f", getprop("/position/longitude-deg") or 0.0));

    setprop(BASE ~ "/orientation/heading-deg",
        num(sprintf("%.1f", getprop("/orientation/heading-deg") or 0.0)));
    setprop(BASE ~ "/orientation/roll-deg",
        num(sprintf("%.1f", getprop("/orientation/roll-deg") or 0.0)));
    setprop(BASE ~ "/orientation/pitch-deg",
        num(sprintf("%.1f", getprop("/orientation/pitch-deg") or 0.0)));

    var ned = get_ned_vel();
    var w = get_wind_ned();
    var sigma_sqrt = math.sqrt(air_density_ratio(alt_ft));

    var f_unit = getprop(BASE ~ "/fine/speed-unit") or "kt";
    var f_type = getprop(BASE ~ "/fine/speed-type") or "TAS";
    var vf_fps = 0.0;
    if (f_type == "GS") {
        vf_fps = math.sqrt(ned[0]*ned[0] + ned[1]*ned[1] + ned[2]*ned[2]);
    } else {
        var an3 = ned[0] - w[0];
        var ae3 = ned[1] - w[1];
        var ad3 = ned[2] - w[2];
        vf_fps = math.sqrt(an3*an3 + ae3*ae3 + ad3*ad3);
        if (f_type == "CAS")
            vf_fps = vf_fps * sigma_sqrt;
    }
    setprop(BASE ~ "/fine/speed-value",
        sprintf("%.1f", from_fps(vf_fps, f_unit)));

    var vs_unit = getprop(BASE ~ "/velocity/vertical-unit") or "ft/min";
    setprop(BASE ~ "/velocity/vertical-value",
        sprintf("%.1f", from_fps(-ned[2], vs_unit)));

    var h_unit = getprop(BASE ~ "/velocity/horizontal-unit") or "kt";
    var h_type = getprop(BASE ~ "/velocity/horizontal-type") or "TAS";
    var vh_fps = 0.0;
    if (h_type == "GS") {
        vh_fps = math.sqrt(ned[0]*ned[0] + ned[1]*ned[1]);
    } else {
        var an = ned[0] - w[0];
        var ae = ned[1] - w[1];
        vh_fps = math.sqrt(an*an + ae*ae);
        if (h_type == "CAS")
            vh_fps = vh_fps * sigma_sqrt;
    }
    setprop(BASE ~ "/velocity/horizontal-value",
        sprintf("%.1f", from_fps(vh_fps, h_unit)));

    var hmag = math.sqrt(ned[0]*ned[0] + ned[1]*ned[1]);
    var az_deg = (hmag > 0.01)
        ? (math.atan2(ned[1], ned[0]) * R2D)
        : (getprop("/orientation/heading-deg") or 0.0);
    if (az_deg < 0.0)
        az_deg += 360.0;
    setprop(BASE ~ "/velocity/azimuth-deg", sprintf("%.1f", az_deg));

    var apt = airportinfo();
    if (apt != nil) {
        setprop(BASE ~ "/position/icao", apt.id);
    }
};

var move_horizontal = func(key, bearing_offset, sign) {
    var val = num(getprop(BASE ~ "/fine/" ~ key ~ "-value"));
    if (val == nil) return;
    var unit = getprop(BASE ~ "/fine/" ~ key ~ "-unit") or "m";
    var dist_m = (unit == "ft") ? (val * FT2M) : val;
    dist_m = dist_m * sign;
    var course = (getprop("/orientation/heading-deg") or 0.0) + bearing_offset;
    if (dist_m < 0.0) {
        dist_m = -dist_m;
        course = course + 180.0;
    }
    var pos = geo.Coord.new().set_latlon(
        getprop("/position/latitude-deg") or 0.0,
        getprop("/position/longitude-deg") or 0.0
    );
    pos.apply_course_distance(course, dist_m);
    setprop("/position/latitude-deg", pos.lat());
    setprop("/position/longitude-deg", pos.lon());
};

var adjust_altitude = func(sign) {
    var val = num(getprop(BASE ~ "/fine/altitude-value"));
    if (val == nil) return;
    var unit = getprop(BASE ~ "/fine/altitude-unit") or "ft";
    var d_ft = (unit == "m") ? (val * M2FT) : val;
    setprop("/position/altitude-ft", (getprop("/position/altitude-ft") or 0.0) + d_ft * sign);
};

var messagebox = func(title, msg) {
    setprop("/sim/gui/dialogs/message/title", title);
    setprop("/sim/gui/dialogs/message/message", msg);
    fgcommand("dialog-show", props.Node.new({ "dialog-name": "message" }));
};

var apply_fine_speed = func() {
    var val = num(getprop(BASE ~ "/fine/speed-value"));
    if (val == nil) return;
    var unit = getprop(BASE ~ "/fine/speed-unit") or "kt";
    var stype = getprop(BASE ~ "/fine/speed-type") or "TAS";
    var target_fps = speed_to_tas_fps(val, unit, stype);
    var ned = get_ned_vel();

    if (stype == "GS") {
        var mag = math.sqrt(ned[0]*ned[0] + ned[1]*ned[1] + ned[2]*ned[2]);
        if (mag > 0.01) {
            var s = target_fps / mag;
            set_ned_vel(ned[0] * s, ned[1] * s, ned[2] * s);
        } else {
            var psi = (getprop("/orientation/heading-deg") or 0.0) * D2R;
            set_ned_vel(target_fps * math.cos(psi), target_fps * math.sin(psi), 0.0);
        }
    } else {
        var w = get_wind_ned();
        var an = ned[0] - w[0];
        var ae = ned[1] - w[1];
        var ad = ned[2] - w[2];
        var mag = math.sqrt(an*an + ae*ae + ad*ad);
        if (mag > 0.01) {
            var s = target_fps / mag;
            set_ned_vel(an * s + w[0], ae * s + w[1], ad * s + w[2]);
        } else {
            var fwd = body_to_ned(target_fps, 0.0, 0.0);
            set_ned_vel(fwd[0] + w[0], fwd[1] + w[1], fwd[2] + w[2]);
        }
    }
};

var apply_orientation = func(axis) {
    var val = num(getprop(BASE ~ "/orientation/" ~ axis ~ "-deg"));
    if (val == nil) return;
    setprop("/orientation/" ~ axis ~ "-deg", val);
};

#var stop_rotation = func() {
#    setprop("/orientation/roll-rate-degps", 0.0);
#    setprop("/orientation/pitch-rate-degps", 0.0);
#    setprop("/orientation/yaw-rate-degps", 0.0);
#}

var apply_position_altitude = func() {
    var val = num(getprop(BASE ~ "/position/altitude-value"));
    if (val == nil) return;
    var unit = getprop(BASE ~ "/position/altitude-unit") or "ft";
    setprop("/position/altitude-ft", (unit == "m") ? (val * M2FT) : val);
};

var apply_position_absolute = func() {
    var latitude = num(getprop(BASE ~ "/position/latitude-deg"));
    if (latitude != nil)
        setprop("/position/latitude-deg", latitude);
    var longitude = num(getprop(BASE ~ "/position/longitude-deg"));
    if (longitude != nil)
        setprop("/position/longitude-deg", longitude);
}

var apply_approach = func() {
    var icao = string.uc(string.trim(getprop(BASE ~ "/position/icao") or ""));
    var rwy_id = string.uc(string.trim(getprop(BASE ~ "/position/runway") or ""));
    if (icao == "" or rwy_id == "") return;

    var apt = airportinfo(icao);
    if (apt == nil) {
        messagebox("Reposition", "Unknown airport: " ~ icao);
        return;
    }
    var rwy = apt.runway(rwy_id);
    if (rwy == nil) {
        messagebox("Reposition", "Unknown runway: " ~ rwy_id ~ " at " ~ icao);
        return;
    }

    var dist = getprop(BASE ~ "/position/distance-value");
    if (dist == nil) {
        messagebox("Reposition", "Approach distance not set.");
        return;
    }
    dist = num(dist);

    var unit = getprop(BASE ~ "/position/distance-unit") or "Nm";
    var dist_m = (unit == "Nm") ? (dist * 1852.0) : (dist * 1000.0);
    var gs_deg = num(getprop(BASE ~ "/position/glideslope-deg")) or 3.0;

    var pos = geo.Coord.new().set_latlon(rwy.lat, rwy.lon);
    if (dist_m >= 0.0) {
        pos.apply_course_distance(rwy.heading + 180.0, dist_m);
    } else {
        pos.apply_course_distance(rwy.heading, -dist_m);
    }

    var alt_ft = apt.elevation * M2FT + dist_m * math.tan(gs_deg * D2R) * M2FT;
    setprop("/position/latitude-deg", pos.lat());
    setprop("/position/longitude-deg", pos.lon());
    setprop("/position/altitude-ft", alt_ft);
    setprop("/orientation/heading-deg", rwy.heading);
};

var apply_position = func() {
    if (getprop(BASE ~ "/position/mode-absolute"))
        apply_position_absolute();
    elsif (getprop(BASE ~ "/position/mode-approach"))
        apply_approach();
}

var apply_vertical_vel = func() {
    var val = num(getprop(BASE ~ "/velocity/vertical-value"));
    if (val == nil) return;
    var unit = getprop(BASE ~ "/velocity/vertical-unit") or "ft/min";
    var vs_fps = to_fps(val, unit);
    var ned = get_ned_vel();
    set_ned_vel(ned[0], ned[1], -vs_fps);
};

var apply_horizontal_vel = func() {
    var val = num(getprop(BASE ~ "/velocity/horizontal-value"));
    if (val == nil) return;
    var unit = getprop(BASE ~ "/velocity/horizontal-unit") or "kt";
    var stype = getprop(BASE ~ "/velocity/horizontal-type") or "TAS";
    var target_fps = speed_to_tas_fps(val, unit, stype);
    var ned = get_ned_vel();

    if (stype == "GS") {
        var hmag = math.sqrt(ned[0]*ned[0] + ned[1]*ned[1]);
        if (hmag > 0.01) {
            var s = target_fps / hmag;
            set_ned_vel(ned[0] * s, ned[1] * s, ned[2]);
        } else {
            var psi = (getprop("/orientation/heading-deg") or 0.0) * D2R;
            set_ned_vel(target_fps * math.cos(psi), target_fps * math.sin(psi), ned[2]);
        }
    } else {
        var w = get_wind_ned();
        var an = ned[0] - w[0];
        var ae = ned[1] - w[1];
        var hmag = math.sqrt(an*an + ae*ae);
        if (hmag > 0.01) {
            var s = target_fps / hmag;
            set_ned_vel(an * s + w[0], ae * s + w[1], ned[2]);
        } else {
            var psi = (getprop("/orientation/heading-deg") or 0.0) * D2R;
            set_ned_vel(target_fps * math.cos(psi) + w[0], target_fps * math.sin(psi) + w[1], ned[2]);
        }
    }
};

var apply_azimuth = func() {
    var az_deg = num(getprop(BASE ~ "/velocity/azimuth-deg"));
    if (az_deg == nil) return;
    var az = az_deg * D2R;
    var ned = get_ned_vel();
    var hmag = math.sqrt(ned[0]*ned[0] + ned[1]*ned[1]);
    set_ned_vel(hmag * math.cos(az), hmag * math.sin(az), ned[2]);
};
